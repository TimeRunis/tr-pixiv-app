import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models.dart';
import '../../data/artwork_image_exporter.dart';
import '../../data/pixiv_cache.dart';
import '../../data/pixiv_client.dart';
import '../../data/ugoira_exporter.dart';
import '../services/app_update.dart';
import '../services/credential_store.dart';
import '../services/network_proxy.dart';
import '../../data/windows_update.dart';

typedef ProxyTester = Future<ProxyTestResult> Function(String? rawProxyUrl);
typedef DirectoryPicker = Future<String?> Function();
typedef AppUpdateChecker = Future<AppUpdateCheckResult> Function();
typedef AppUpdateDownloader = Future<String> Function(
  AppUpdateInfo info,
  void Function(int received, int? total) onProgress,
);
typedef AppUpdateExtractor = Future<String> Function(
  AppUpdateInfo info,
  String archivePath,
);
typedef AppUpdateApplier = Future<void> Function(String extractedPath);

/// 应用级状态：主题、账号会话、浏览历史和搜索历史。
class AppController extends ChangeNotifier {
  AppController({
    required this.api,
    required this.credentials,
    required this.prefs,
    UgoiraExporter? exporter,
    ArtworkImageExporter? imageExporter,
    PixivCache? cache,
    this.imageFetcher,
    ProxyTester? proxyTester,
    this.directoryPicker,
    this.updateChecker,
    this.updateDownloader,
    this.updateExtractor,
    this.updateApplier,
    this.onProxyChanged,
  }) : exporter = exporter ?? UgoiraExporter(),
       imageExporter = imageExporter ?? ArtworkImageExporter(),
       cache = cache ?? PixivCache.disabled(),
       proxyTester = proxyTester ?? testProxyConnection {
    imageService = PixivImageService(cache: this.cache, fetcher: imageFetcher);
  }

  static const themeKey = 'theme_mode';
  static const allowR18Key = 'allow_r18';
  static const followingR18Key = 'following_allow_r18';
  static const clipboardKey = 'read_clipboard_on_launch';
  static const defaultOriginalImageKey = 'default_original_image';
  static const recentKey = 'recent_artworks_v1';
  static const searchHistoryKey = 'search_history_v1';
  static const proxyKey = 'http_proxy_url';
  static const cacheDirectoryKey = 'cache_directory';
  static const cacheImageLimitKey = 'cache_image_limit_mb';
  static const cacheUgoiraLimitKey = 'cache_ugoira_limit_mb';
  static const autoDownloadUpdatesKey = 'auto_download_updates';
  static const updateCheckFrequencyKey = 'update_check_frequency';
  static const lastUpdateCheckKey = 'last_update_check_at';

  final PixivApi api;
  final CredentialStore credentials;
  final SharedPreferences prefs;
  final UgoiraExporter exporter;
  final ArtworkImageExporter imageExporter;
  final PixivCache cache;
  final PixivImageFetcher? imageFetcher;
  final ProxyTester proxyTester;
  final DirectoryPicker? directoryPicker;
  final AppUpdateChecker? updateChecker;
  final AppUpdateDownloader? updateDownloader;
  final AppUpdateExtractor? updateExtractor;
  final AppUpdateApplier? updateApplier;
  final ValueChanged<String?>? onProxyChanged;
  late final PixivImageService imageService;

  bool _initialized = false;
  ThemeMode _themeMode = ThemeMode.system;
  bool _allowR18 = false;
  bool _followingR18 = false;
  bool _readClipboardOnLaunch = true;
  bool _defaultOriginalImage = false;
  String? _sessionId;
  List<Artwork> _recentArtworks = [];
  List<String> _searchHistory = [];
  String? _credentialWarning;
  String? _proxyUrl;
  String? _cacheWarning;
  bool _autoDownloadUpdates = false;
  UpdateCheckFrequency _updateCheckFrequency = UpdateCheckFrequency.daily;
  DateTime? _lastUpdateCheck;
  AppUpdateCheckResult? _updateResult;
  bool _updateChecking = false;
  bool _updateDownloading = false;
  bool _updateExtracting = false;
  bool _updateInstalling = false;
  double? _updateDownloadProgress;
  String? _updateError;
  String? _updateDownloadError;
  String? _updateApplyError;
  String? _downloadedUpdatePath;
  String? _downloadedUpdateVersion;
  String? _extractedUpdatePath;
  String? _updateExtractError;
  DateTime? _lastUpdateProgressNotificationAt;
  double? _lastNotifiedUpdateProgress;
  int _followRevision = 0;

  bool get initialized => _initialized;
  ThemeMode get themeMode => _themeMode;
  bool get allowR18 => _allowR18;
  bool get followingR18 => _followingR18;
  bool get readClipboardOnLaunch => _readClipboardOnLaunch;
  bool get defaultOriginalImage => _defaultOriginalImage;
  String? get sessionId => _sessionId;
  bool get signedIn => _sessionId != null && _sessionId!.isNotEmpty;
  String? get credentialWarning => _credentialWarning;
  String? get proxyUrl => _proxyUrl;
  String? get cacheWarning => _cacheWarning;
  String? get cacheDirectoryPath => cache.directory?.path;
  int get cacheImageLimitMb => cache.imageLimit ~/ (1024 * 1024);
  int get cacheUgoiraLimitMb => cache.ugoiraLimit ~/ (1024 * 1024);
  bool get autoDownloadUpdates => _autoDownloadUpdates;
  UpdateCheckFrequency get updateCheckFrequency => _updateCheckFrequency;
  DateTime? get lastUpdateCheck => _lastUpdateCheck;
  AppUpdateCheckResult? get updateResult => _updateResult;
  bool get updateChecking => _updateChecking;
  bool get updateDownloading => _updateDownloading;
  bool get updateExtracting => _updateExtracting;
  bool get updateInstalling => _updateInstalling;
  double? get updateDownloadProgress => _updateDownloadProgress;
  String? get updateError => _updateError;
  String? get updateDownloadError => _updateDownloadError;
  String? get updateApplyError => _updateApplyError;
  String? get downloadedUpdatePath => _downloadedUpdatePath;
  String? get downloadedUpdateVersion => _downloadedUpdateVersion;
  String? get extractedUpdatePath => _extractedUpdatePath;
  String? get updateExtractError => _updateExtractError;
  int get followRevision => _followRevision;
  List<Artwork> get recentArtworks => List.unmodifiable(_recentArtworks);
  List<String> get searchHistory => List.unmodifiable(_searchHistory);

  Future<void> initialize() async {
    if (_initialized) return;
    _themeMode = switch (prefs.getString(themeKey)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    _allowR18 = prefs.getBool(allowR18Key) ?? false;
    _followingR18 = prefs.getBool(followingR18Key) ?? false;
    _readClipboardOnLaunch = prefs.getBool(clipboardKey) ?? true;
    _defaultOriginalImage = prefs.getBool(defaultOriginalImageKey) ?? false;
    final imageLimitMb = prefs.getInt(cacheImageLimitKey) ?? 0;
    final ugoiraLimitMb = prefs.getInt(cacheUgoiraLimitKey) ?? 0;
    cache.setLimits(
      imageLimit: (imageLimitMb < 0 ? 0 : imageLimitMb) * 1024 * 1024,
      ugoiraLimit: (ugoiraLimitMb < 0 ? 0 : ugoiraLimitMb) * 1024 * 1024,
    );
    if (cache.enabled) {
      final customDirectory = prefs.getString(cacheDirectoryKey)?.trim() ?? '';
      if (customDirectory.isNotEmpty) {
        try {
          await cache.useDirectory(Directory(customDirectory));
        } catch (error) {
          _cacheWarning = '无法使用自定义缓存文件夹，已临时改用默认位置：$error';
        }
      }
      if (cache.imageLimit > 0 || cache.ugoiraLimit > 0) {
        unawaited(cache.prune());
      }
    }
    _autoDownloadUpdates = prefs.getBool(autoDownloadUpdatesKey) ?? false;
    _updateCheckFrequency = UpdateCheckFrequency.fromName(
      prefs.getString(updateCheckFrequencyKey),
    );
    _lastUpdateCheck = DateTime.tryParse(
      prefs.getString(lastUpdateCheckKey) ?? '',
    );
    _searchHistory = (prefs.getStringList(searchHistoryKey) ?? const [])
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
    _recentArtworks = _decodeRecent(prefs.getStringList(recentKey) ?? const []);
    if (prefs.containsKey(proxyKey)) {
      try {
        _proxyUrl = normalizeProxyUrl(prefs.getString(proxyKey));
      } on FormatException {
        _proxyUrl = null;
      }
    } else {
      _proxyUrl = environmentProxyUrl();
    }
    api.setProxy(_proxyUrl);
    imageService.setProxy(_proxyUrl);
    onProxyChanged?.call(_proxyUrl);

    try {
      final stored = await credentials.read();
      if (stored != null && stored.isNotEmpty) {
        _sessionId = stored;
        api.setSessionId(stored);
      } else if (prefs.getBool('had_session') ?? false) {
        _credentialWarning = '系统安全存储中没有找到上次的登录会话，请重新登录。';
      }
    } catch (_) {
      _credentialWarning = '读取系统安全存储失败，请重新登录或检查系统凭据服务。';
    }
    if (_sessionId == null) _followingR18 = false;

    _initialized = true;
    notifyListeners();

    if (_sessionId != null) {
      unawaited(_verifyStoredSession());
    }
  }

  Future<void> _verifyStoredSession() async {
    final checking = _sessionId;
    if (checking == null) return;
    try {
      final valid = await api.validateSession();
      if (!valid && _sessionId == checking) {
        await _clearSession(clearStoredCredential: true);
      }
    } on PixivException catch (error) {
      // 离线时保留会话，只有服务端明确表示登录失效才退出。
      if (error.needsLogin && _sessionId == checking) {
        await _clearSession(clearStoredCredential: true);
      }
    } catch (_) {
      // 启动校验失败不应打断浏览；后续请求返回登录失效时会再次提示。
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    await prefs.setString(themeKey, switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
  }

  Future<void> setAllowR18(bool value) async {
    if (!signedIn && value) return;
    if (_allowR18 == value) return;
    _allowR18 = value;
    notifyListeners();
    await prefs.setBool(allowR18Key, value);
  }

  /// 关注页自己的 R-18 范围，与搜索的 [allowR18] 相互独立。
  Future<void> setFollowingR18(bool value) async {
    if (!signedIn && value) return;
    if (_followingR18 == value) return;
    _followingR18 = value;
    notifyListeners();
    await prefs.setBool(followingR18Key, value);
  }

  Future<void> setReadClipboardOnLaunch(bool value) async {
    if (_readClipboardOnLaunch == value) return;
    _readClipboardOnLaunch = value;
    notifyListeners();
    await prefs.setBool(clipboardKey, value);
  }

  Future<void> setDefaultOriginalImage(bool value) async {
    if (_defaultOriginalImage == value) return;
    _defaultOriginalImage = value;
    notifyListeners();
    await prefs.setBool(defaultOriginalImageKey, value);
  }

  /// 保存 HTTP / SOCKS5 代理；传空字符串表示明确改用直连。
  Future<void> setProxyUrl(String? raw) async {
    final normalized = normalizeProxyUrl(raw);
    _proxyUrl = normalized;
    api.setProxy(normalized);
    imageService.setProxy(normalized);
    onProxyChanged?.call(normalized);
    notifyListeners();
    await prefs.setString(proxyKey, normalized ?? '');
  }

  /// 对当前填写的代理（不保存）发起一次真实的连通性测试。
  Future<ProxyTestResult> testProxy(String? rawProxyUrl) =>
      proxyTester(rawProxyUrl);

  /// 用户自定义的缓存上限（单位 MB）；0 表示不限制。
  Future<void> setCacheLimits({
    required int? imageMegabytes,
    required int? ugoiraMegabytes,
  }) async {
    final image = imageMegabytes == null || imageMegabytes < 0
        ? 0
        : imageMegabytes;
    final ugoira = ugoiraMegabytes == null || ugoiraMegabytes < 0
        ? 0
        : ugoiraMegabytes;
    cache.setLimits(
      imageLimit: image * 1024 * 1024,
      ugoiraLimit: ugoira * 1024 * 1024,
    );
    await prefs.setInt(cacheImageLimitKey, image);
    await prefs.setInt(cacheUgoiraLimitKey, ugoira);
    // 调低上限后立即执行清理；不限制时 prune 不做事。
    await cache.prune();
    notifyListeners();
  }

  /// 选择新缓存文件夹，把已有缓存迁移过去并持久化新位置。
  Future<CacheMigrationResult> relocateCacheDirectory(String path) async {
    final trimmed = path.trim();
    if (trimmed.isEmpty) {
      throw const CacheMigrationException('请选择有效的缓存文件夹。');
    }
    final result = await cache.relocate(Directory(trimmed));
    if (result.changed) {
      await prefs.setString(cacheDirectoryKey, cache.directory!.path);
      _cacheWarning = null;
      notifyListeners();
    }
    return result;
  }

  /// 打开系统文件夹选择器；可通过构造参数注入以方便测试。
  Future<String?> pickCacheDirectory() async {
    final picker =
        directoryPicker ?? () => getDirectoryPath(confirmButtonText: '选择缓存文件夹');
    return picker();
  }

  Future<void> setAutoDownloadUpdates(bool value) async {
    if (_autoDownloadUpdates == value) return;
    _autoDownloadUpdates = value;
    await prefs.setBool(autoDownloadUpdatesKey, value);
    notifyListeners();
    if (value &&
        _updateResult?.hasUpdate == true &&
        !_updateDownloading &&
        !_updateExtracting) {
      unawaited(downloadUpdate(replace: true));
    }
  }

  Future<void> setUpdateCheckFrequency(UpdateCheckFrequency value) async {
    if (_updateCheckFrequency == value) return;
    _updateCheckFrequency = value;
    await prefs.setString(updateCheckFrequencyKey, value.name);
    notifyListeners();
  }

  /// 启动时由 main 调用，按「更新检查频率」决定是否发起检查。
  Future<void> checkForUpdatesIfDue() async {
    if (!_initialized) return;
    if (!_updateCheckFrequency.isDue(_lastUpdateCheck, DateTime.now())) return;
    await checkForUpdates();
  }

  Future<void> checkForUpdates() async {
    if (_updateChecking) return;
    _updateChecking = true;
    _updateError = null;
    notifyListeners();
    try {
      final checker = updateChecker ?? _checkForUpdatesOverNetwork;
      final result = await checker();
      _updateResult = result;
      if (!result.hasUpdate ||
          result.info == null ||
          result.info!.version != _downloadedUpdateVersion) {
        _updateDownloadError = null;
        _updateApplyError = null;
        _updateExtractError = null;
        if (!result.hasUpdate) {
          _downloadedUpdatePath = null;
          _downloadedUpdateVersion = null;
          _extractedUpdatePath = null;
        }
      }
      if (result.hasUpdate &&
          result.info?.downloadUrl.isNotEmpty == true &&
          _autoDownloadUpdates &&
          (defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.android)) {
        unawaited(downloadUpdate(replace: true));
      }
    } on AppUpdateException catch (error) {
      _updateError = error.message;
      _updateResult = null;
    } catch (_) {
      _updateError = '检查更新失败，请稍后重试。';
      _updateResult = null;
    } finally {
      _lastUpdateCheck = DateTime.now();
      await prefs.setString(
        lastUpdateCheckKey,
        _lastUpdateCheck!.toIso8601String(),
      );
      _updateChecking = false;
      notifyListeners();
    }
  }

  Future<void> downloadUpdate({bool replace = false}) async {
    if ((defaultTargetPlatform != TargetPlatform.windows &&
            defaultTargetPlatform != TargetPlatform.android) ||
        _updateDownloading ||
        _updateExtracting ||
        _updateInstalling) {
      return;
    }
    final info = _updateResult?.info;
    if (info == null || _updateResult?.hasUpdate != true) return;
    _updateDownloading = true;
    _updateDownloadProgress = 0;
    _lastUpdateProgressNotificationAt = null;
    _lastNotifiedUpdateProgress = null;
    _updateDownloadError = null;
    _updateApplyError = null;
    _updateExtractError = null;
    _extractedUpdatePath = null;
    notifyListeners();
    try {
      final downloader = updateDownloader ?? _downloadUpdateOverNetwork;
      final path = await downloader(info, (received, total) {
        final progress = total != null && total > 0
            ? (received / total).clamp(0.0, 1.0).toDouble()
            : null;
        _updateDownloadProgress = progress;
        final now = DateTime.now();
        final elapsed = _lastUpdateProgressNotificationAt == null
            ? const Duration(days: 1)
            : now.difference(_lastUpdateProgressNotificationAt!);
        final changedEnough =
            progress == null ||
            _lastNotifiedUpdateProgress == null ||
            progress >= 1 ||
            (progress - _lastNotifiedUpdateProgress!).abs() >= 0.01;
        // Download callbacks can arrive much faster than Flutter can paint.
        // Throttle rebuilds while retaining the current value for the next
        // state notification, so the native window remains responsive.
        if (changedEnough && elapsed >= const Duration(milliseconds: 50)) {
          _lastUpdateProgressNotificationAt = now;
          _lastNotifiedUpdateProgress = progress;
          notifyListeners();
        }
      });
      _downloadedUpdatePath = path;
      _downloadedUpdateVersion = info.version;
      _updateDownloading = false;
      _updateDownloadProgress = null;
      final androidInstaller =
          defaultTargetPlatform == TargetPlatform.android &&
          updateExtractor == null &&
          updateApplier == null;
      if (androidInstaller) {
        if (replace) await installDownloadedUpdate();
        return;
      }
      _updateExtracting = true;
      notifyListeners();
      try {
        final extractor = updateExtractor ?? extractAppUpdateInBackground;
        _extractedUpdatePath = await extractor(info, path);
        if (replace && _extractedUpdatePath != null) {
          final applier = updateApplier ?? WindowsUpdate.apply;
          try {
            await applier(_extractedUpdatePath!);
          } on AppUpdateException catch (error) {
            _updateApplyError = error.message;
          } catch (error) {
            _updateApplyError = '自动替换更新失败：$error';
          }
        }
      } on AppUpdateException catch (error) {
        _updateExtractError = error.message;
      } catch (error) {
        _updateExtractError = '自动解压更新包失败：$error\n请手动解压：$path';
      } finally {
        _updateExtracting = false;
      }
    } on AppUpdateException catch (error) {
      _updateDownloadError = error.message;
    } catch (_) {
      _updateDownloadError = '下载更新包失败，请稍后重试。';
    } finally {
      _updateDownloading = false;
      _updateExtracting = false;
      _updateDownloadProgress = null;
      notifyListeners();
    }
  }

  Future<void> installDownloadedUpdate() async {
    if (defaultTargetPlatform != TargetPlatform.android ||
        _updateInstalling ||
        _downloadedUpdatePath == null) {
      return;
    }
    _updateInstalling = true;
    _updateDownloadError = null;
    notifyListeners();
    try {
      await installAndroidUpdate(_downloadedUpdatePath!);
    } on AppUpdateException catch (error) {
      _updateDownloadError = error.message;
    } catch (_) {
      _updateDownloadError = '无法打开 Android 安装程序，请稍后重试。';
    } finally {
      _updateInstalling = false;
      notifyListeners();
    }
  }

  Future<AppUpdateCheckResult> _checkForUpdatesOverNetwork() async {
    final client = createProxiedHttpClient(proxyUrl: _proxyUrl);
    try {
      final android = defaultTargetPlatform == TargetPlatform.android;
      return await checkForAppUpdate(
        client: client,
        currentVersion: await readInstalledAppVersion(),
        releasePageOnly: defaultTargetPlatform == TargetPlatform.iOS,
        target: android ? AppUpdateTarget.android : AppUpdateTarget.windows,
        androidAbi: android ? await readAndroidAbi() : null,
      );
    } finally {
      client.close();
    }
  }

  Future<String> _downloadUpdateOverNetwork(
    AppUpdateInfo info,
    void Function(int received, int? total) onProgress,
  ) async {
    final client = createProxiedHttpClient(proxyUrl: _proxyUrl);
    try {
      final directory = await defaultUpdateDownloadDirectory();
      return await downloadAppUpdate(
        info: info,
        client: client,
        directory: directory,
        onProgress: onProgress,
      );
    } finally {
      client.close();
    }
  }

  /// 关注画师；成功后通知关注页刷新（不改变搜索的 R-18 设置）。
  Future<void> followUser(String userId) async {
    await api.followUser(userId);
    _followRevision++;
    notifyListeners();
  }

  /// 取消关注画师；成功后通知关注页刷新。
  Future<void> unfollowUser(String userId) async {
    await api.unfollowUser(userId);
    _followRevision++;
    notifyListeners();
  }

  /// 验证并保存用户粘贴的 PHPSESSID。
  Future<void> connectSession(String rawSession) async {
    final normalized = normalizeSessionId(rawSession);
    if (normalized == null) {
      throw const PixivException(
        'Session ID 格式不正确，请粘贴完整的 PHPSESSID 或包含它的 Cookie 文本。',
      );
    }
    final previous = _sessionId;
    api.setSessionId(normalized);
    try {
      final valid = await api.validateSession();
      if (!valid) {
        throw const PixivException('pixiv 没有接受这个会话，请确认已登录并重新复制 PHPSESSID。');
      }
    } catch (_) {
      api.setSessionId(previous);
      rethrow;
    }
    _sessionId = normalized;
    try {
      await credentials.write(normalized);
      _credentialWarning = null;
    } catch (_) {
      _credentialWarning = '登录已生效，但会话未能写入系统安全存储，下次启动可能需要重新登录。';
    }
    await prefs.setBool('had_session', true);
    notifyListeners();
  }

  Future<void> signOut() => _clearSession(clearStoredCredential: true);

  Future<void> _clearSession({required bool clearStoredCredential}) async {
    _sessionId = null;
    _allowR18 = false;
    _followingR18 = false;
    api.setSessionId(null);
    notifyListeners();
    await prefs.setBool(allowR18Key, false);
    await prefs.setBool(followingR18Key, false);
    await prefs.setBool('had_session', false);
    if (clearStoredCredential) {
      try {
        await credentials.clear();
      } catch (_) {
        _credentialWarning = '会话已退出，但未能清理系统安全存储中的旧凭据。';
        notifyListeners();
      }
    }
  }

  Future<void> addRecent(Artwork artwork) async {
    if (artwork.id.isEmpty) return;
    _recentArtworks.removeWhere((item) => item.id == artwork.id);
    _recentArtworks.insert(0, artwork);
    if (_recentArtworks.length > 30) {
      _recentArtworks = _recentArtworks.take(30).toList();
    }
    notifyListeners();
    await _persistRecent();
  }

  Future<void> clearRecent() async {
    if (_recentArtworks.isEmpty) return;
    _recentArtworks = [];
    notifyListeners();
    await _persistRecent();
  }

  Future<void> _persistRecent() async {
    await prefs.setStringList(
      recentKey,
      _recentArtworks.map((artwork) => jsonEncode(artwork.toJson())).toList(),
    );
  }

  List<Artwork> _decodeRecent(List<String> raw) {
    final result = <Artwork>[];
    final seen = <String>{};
    for (final item in raw) {
      try {
        final decoded = jsonDecode(item);
        if (decoded is! Map) continue;
        final artwork = Artwork.fromJson(Map<String, dynamic>.from(decoded));
        if (artwork.id.isNotEmpty && seen.add(artwork.id)) result.add(artwork);
      } catch (_) {
        // 单条历史损坏不应影响整个历史列表。
      }
    }
    return result.take(30).toList();
  }

  Future<void> addSearch(String keyword) async {
    final value = keyword.trim();
    if (value.isEmpty) return;
    _searchHistory.remove(value);
    _searchHistory.insert(0, value);
    if (_searchHistory.length > 12) {
      _searchHistory = _searchHistory.take(12).toList();
    }
    notifyListeners();
    await prefs.setStringList(searchHistoryKey, _searchHistory);
  }

  Future<void> removeSearch(String keyword) async {
    if (!_searchHistory.remove(keyword)) return;
    notifyListeners();
    await prefs.setStringList(searchHistoryKey, _searchHistory);
  }

  Future<void> clearSearchHistory() async {
    if (_searchHistory.isEmpty) return;
    _searchHistory = [];
    notifyListeners();
    await prefs.setStringList(searchHistoryKey, []);
  }

  @override
  void dispose() {
    imageService.close();
    api.close();
    super.dispose();
  }
}
