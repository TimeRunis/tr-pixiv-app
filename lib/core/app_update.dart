import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/services.dart';

/// 与 pubspec.yaml 的 version 保持一致；自动 / 手动更新都以此为准。
const appVersion = '1.0.2';
const appBuildNumber = 5;

/// 更新只读取这个 GitHub 仓库的 Release，不再提供自定义更新源。
const appUpdateRepository = 'TimeRunis/tr-pixiv-app';
const appUpdateRepositoryUrl = 'https://github.com/$appUpdateRepository';
const appUpdateReleasesUrl = '$appUpdateRepositoryUrl/releases/latest';
const appUpdateApiUrl =
    'https://api.github.com/repos/$appUpdateRepository/releases/latest';
const appUpdateExpandedAssetsUrl =
    '$appUpdateRepositoryUrl/releases/expanded_assets';

const maxUpdateDownloadBytes = 512 * 1024 * 1024;
const maxExtractedUpdateBytes = 1024 * 1024 * 1024;

enum AppUpdateTarget { windows, android, ios }

const _androidUpdateChannel = MethodChannel('app.trpixiv/update');

Future<String?> readAndroidAbi() async {
  try {
    final value = await _androidUpdateChannel.invokeMethod<String>('getAbi');
    return value?.trim().toLowerCase();
  } catch (_) {
    return null;
  }
}

Future<void> installAndroidUpdate(String path) async {
  if (path.trim().isEmpty) {
    throw const AppUpdateException('更新包路径为空，无法安装。');
  }
  try {
    await _androidUpdateChannel.invokeMethod<void>('installApk', {
      'path': path,
    });
  } on PlatformException catch (error) {
    throw AppUpdateException(error.message ?? '无法打开 Android 安装程序。');
  } catch (error) {
    throw AppUpdateException('无法打开 Android 安装程序：$error');
  }
}

/// Read the installed package version and fall back to the app's declared version.
Future<String> readInstalledAppVersion() async {
  try {
    final version = normalizeAppVersion(
      (await PackageInfo.fromPlatform()).version,
    );
    if (RegExp(r'^\d+(\.\d+)*$').hasMatch(version)) return version;
  } catch (_) {
    // Some platform launch contexts do not expose package metadata.
  }
  return appVersion;
}

enum UpdateCheckFrequency {
  everyLaunch('每次启动', null),
  daily('每天', 1),
  weekly('每周', 7),
  monthly('每月', 30),
  never('从不', null);

  const UpdateCheckFrequency(this.label, this.days);
  final String label;
  final int? days;

  bool isDue(DateTime? lastCheck, DateTime now) {
    if (this == UpdateCheckFrequency.never) return false;
    if (lastCheck == null) return true;
    if (this == UpdateCheckFrequency.everyLaunch) return true;
    return now.difference(lastCheck) >= Duration(days: days!);
  }

  static UpdateCheckFrequency fromName(String? name) =>
      UpdateCheckFrequency.values.firstWhere(
        (item) => item.name == name,
        orElse: () => UpdateCheckFrequency.daily,
      );
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.downloadUrl,
    required this.releaseUrl,
    this.notes = '',
    this.sha256,
    this.fileName,
  });

  final String version;
  final String downloadUrl;
  final String releaseUrl;
  final String notes;
  final String? sha256;
  final String? fileName;
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    this.info,
  });

  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final AppUpdateInfo? info;
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 读取数字版本号并规范化（去掉 v 前缀、预发布标识和构建号）。
String normalizeAppVersion(String raw) {
  var value = raw.trim();
  if (value.startsWith('v') || value.startsWith('V')) {
    value = value.substring(1);
  }
  final end = value.indexOf(RegExp(r'[+\- ]'));
  if (end >= 0) value = value.substring(0, end);
  return value;
}

/// 比较点分数字版本号，返回负数 / 0 / 正数。无法识别时视为格式错误。
int compareAppVersions(String a, String b) {
  List<int> parse(String raw) {
    final values = normalizeAppVersion(raw)
        .split('.')
        .map((part) => int.tryParse(part))
        .toList();
    if (values.isEmpty || values.every((value) => value == null)) {
      throw const AppUpdateException('更新版本号格式不正确。');
    }
    return values.map((value) => value ?? 0).toList();
  }

  final left = parse(a);
  final right = parse(b);
  final length = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    final l = i < left.length ? left[i] : 0;
    final r = i < right.length ? right[i] : 0;
    if (l != r) return l.compareTo(r);
  }
  return 0;
}

/// 解析 GitHub「获取最新 Release」API 的响应，选取当前平台资产。
AppUpdateInfo parseGithubReleaseInfo(
  Map<String, dynamic> json, {
  bool releasePageOnly = false,
  AppUpdateTarget target = AppUpdateTarget.windows,
  String? androidAbi,
}) {
  final tag = _nonEmpty(json['tag_name'] ?? json['tagName']);
  if (tag == null) {
    throw const AppUpdateException('GitHub Release 缺少版本标签。');
  }
  final version = normalizeAppVersion(tag);
  if (!RegExp(r'^\d+(\.\d+)*$').hasMatch(version)) {
    throw const AppUpdateException('GitHub Release 的版本标签格式无法识别。');
  }
  final releaseUrl =
      _nonEmpty(json['html_url']) ??
      '$appUpdateRepositoryUrl/releases/tag/$tag';
  if (releasePageOnly) {
    return AppUpdateInfo(
      version: version,
      downloadUrl: '',
      releaseUrl: releaseUrl,
      notes: _nonEmpty(json['body']) ?? '',
    );
  }
  final assets = json['assets'];
  Map<String, dynamic>? chosen;
  Map<String, dynamic>? fallback;
  if (assets is List) {
    for (final raw in assets) {
      if (raw is! Map) continue;
      final asset = Map<String, dynamic>.from(raw);
      final name = _nonEmpty(asset['name'])?.toLowerCase() ?? '';
      final url = _nonEmpty(asset['browser_download_url']);
      if (url == null) continue;
      final candidate = target == AppUpdateTarget.windows
          ? name.endsWith('.zip')
          : target == AppUpdateTarget.android &&
                name.endsWith('.apk') &&
                _androidAbiMatches(name, androidAbi);
      if (!candidate) continue;
      fallback ??= asset;
      if (target == AppUpdateTarget.android ||
          name.contains('windows') ||
          name.contains('win64') ||
          name.contains('win-')) {
        chosen = asset;
        break;
      }
    }
  }
  chosen ??= fallback;
  if (chosen == null) {
    throw AppUpdateException(
      target == AppUpdateTarget.android
          ? 'GitHub Release v$version 没有提供当前 Android 架构的 APK 更新包。'
          : 'GitHub Release v$version 没有提供 Windows 的 ZIP 更新包。',
    );
  }
  final downloadUrl = _nonEmpty(chosen['browser_download_url']);
  if (downloadUrl == null) {
    throw AppUpdateException(
      target == AppUpdateTarget.android
          ? 'GitHub Release 的 APK 资产缺少下载地址。'
          : 'GitHub Release 的 ZIP 资产缺少下载地址。',
    );
  }
  final digest = _nonEmpty(chosen['digest']);
  String? checksum;
  if (digest != null && digest.toLowerCase().startsWith('sha256:')) {
    checksum = digest.substring('sha256:'.length).trim().toLowerCase();
  }
  return AppUpdateInfo(
    version: version,
    downloadUrl: downloadUrl,
    releaseUrl: releaseUrl,
    notes: _nonEmpty(json['body']) ?? '',
    sha256: checksum,
    fileName: _nonEmpty(chosen['name']),
  );
}

/// 通过 GitHub Releases API 检查最新版本；仅接受当前仓库公开的最新 Release。
Future<AppUpdateCheckResult> checkForAppUpdate({
  required http.Client client,
  String currentVersion = appVersion,
  bool releasePageOnly = false,
  AppUpdateTarget target = AppUpdateTarget.windows,
  String? androidAbi,
  Duration timeout = const Duration(seconds: 15),
}) async {
  http.Response response;
  try {
    response = await client
        .get(
          Uri.parse(appUpdateApiUrl),
          headers: {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'TR-Pixiv/$currentVersion',
            'X-GitHub-Api-Version': '2022-11-28',
          },
        )
        .timeout(timeout);
  } on TimeoutException {
    throw const AppUpdateException('检查更新超时，请检查网络或代理后重试。');
  } on SocketException {
    throw const AppUpdateException('无法连接 GitHub，请检查网络或代理后重试。');
  } on http.ClientException {
    throw const AppUpdateException('检查更新失败，请检查网络后重试。');
  }
  if (response.statusCode == 404) {
    throw const AppUpdateException('GitHub 仓库还没有可用的 Release 发布。');
  }
  if (response.statusCode == 403 || response.statusCode == 429) {
    return _checkForAppUpdateFromReleasePage(
      client: client,
      currentVersion: currentVersion,
      releasePageOnly: releasePageOnly,
      target: target,
      androidAbi: androidAbi,
      timeout: timeout,
    );
  }
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw AppUpdateException('GitHub API 返回 HTTP ${response.statusCode}。');
  }
  Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(response.bodyBytes));
  } on FormatException {
    throw const AppUpdateException('GitHub Release 返回了无法识别的数据。');
  }
  if (decoded is! Map) {
    throw const AppUpdateException('GitHub Release 返回了无法识别的数据。');
  }
  final data = Map<String, dynamic>.from(decoded);
  final tag = _nonEmpty(data['tag_name'] ?? data['tagName']);
  if (tag == null) {
    throw const AppUpdateException('GitHub Release 缺少版本标签。');
  }
  final latestVersion = normalizeAppVersion(tag);
  final hasUpdate = compareAppVersions(latestVersion, currentVersion) > 0;
  if (!hasUpdate) {
    // 已经是最新版本时不需要 Release 提供 Windows ZIP 资产。
    return AppUpdateCheckResult(
      currentVersion: normalizeAppVersion(currentVersion),
      latestVersion: latestVersion,
      hasUpdate: false,
    );
  }
  final info = parseGithubReleaseInfo(
    data,
    releasePageOnly: releasePageOnly,
    target: target,
    androidAbi: androidAbi,
  );
  return AppUpdateCheckResult(
    currentVersion: normalizeAppVersion(currentVersion),
    latestVersion: latestVersion,
    hasUpdate: true,
    info: info,
  );
}

/// GitHub API 按出口 IP 限流时，从公开 Release 页面读取同一份信息。
///
/// Release 页面和 expanded_assets 页面不使用 api.github.com 的匿名 API
/// 配额。资产链接仍然是 GitHub 官方下载地址，因此下载和 SHA-256 校验逻辑
/// 与 API 路径保持一致。
Future<AppUpdateCheckResult> _checkForAppUpdateFromReleasePage({
  required http.Client client,
  required String currentVersion,
  required bool releasePageOnly,
  required AppUpdateTarget target,
  required String? androidAbi,
  required Duration timeout,
}) async {
  http.Response page;
  try {
    page = await client
        .get(
          Uri.parse(appUpdateReleasesUrl),
          headers: const {
            'Accept': 'text/html,application/xhtml+xml',
            'User-Agent': 'TR-Pixiv-update',
          },
        )
        .timeout(timeout);
  } on TimeoutException {
    throw const AppUpdateException('检查更新超时，请检查网络或代理后重试。');
  } on SocketException {
    throw const AppUpdateException('无法连接 GitHub，请检查网络或代理后重试。');
  } on http.ClientException {
    throw const AppUpdateException('检查更新失败，请检查网络后重试。');
  }
  if (page.statusCode == 404) {
    throw const AppUpdateException('GitHub 仓库还没有可用的 Release 发布。');
  }
  if (page.statusCode == 403 || page.statusCode == 429) {
    throw const AppUpdateException('GitHub API 请求受限，请稍后再试。');
  }
  if (page.statusCode < 200 || page.statusCode >= 300) {
    throw AppUpdateException('GitHub Release 页面返回 HTTP ${page.statusCode}。');
  }

  final html = utf8.decode(page.bodyBytes, allowMalformed: true);
  final tag = _extractReleaseTag(html);
  if (tag == null) {
    throw const AppUpdateException('GitHub Release 页面缺少版本标签。');
  }
  final version = normalizeAppVersion(tag);
  if (!RegExp(r'^\d+(\.\d+)*$').hasMatch(version)) {
    throw const AppUpdateException('GitHub Release 的版本标签格式无法识别。');
  }
  final current = normalizeAppVersion(currentVersion);
  final releaseUrl = '$appUpdateRepositoryUrl/releases/tag/$tag';
  if (compareAppVersions(version, current) <= 0) {
    return AppUpdateCheckResult(
      currentVersion: current,
      latestVersion: version,
      hasUpdate: false,
    );
  }
  final notes = _extractHtmlMetaContent(html, 'og:description') ?? '';
  if (releasePageOnly) {
    return AppUpdateCheckResult(
      currentVersion: current,
      latestVersion: version,
      hasUpdate: true,
      info: AppUpdateInfo(
        version: version,
        downloadUrl: '',
        releaseUrl: releaseUrl,
        notes: notes,
      ),
    );
  }

  http.Response assetsPage;
  try {
    assetsPage = await client
        .get(
          Uri.parse('$appUpdateExpandedAssetsUrl/$tag'),
          headers: const {
            'Accept': 'text/html,application/xhtml+xml',
            'User-Agent': 'TR-Pixiv-update',
          },
        )
        .timeout(timeout);
  } on TimeoutException {
    throw const AppUpdateException('读取更新包列表超时，请稍后重试。');
  } on SocketException {
    throw const AppUpdateException('无法连接 GitHub 更新包列表，请检查网络或代理后重试。');
  } on http.ClientException {
    throw const AppUpdateException('读取更新包列表失败，请稍后重试。');
  }
  if (assetsPage.statusCode < 200 || assetsPage.statusCode >= 300) {
    throw AppUpdateException('GitHub 更新包列表返回 HTTP ${assetsPage.statusCode}。');
  }
  final assets = _parseReleasePageAssets(
    utf8.decode(assetsPage.bodyBytes, allowMalformed: true),
  );
  final info = parseGithubReleaseInfo(
    <String, dynamic>{
      'tag_name': tag,
      'html_url': releaseUrl,
      'body': notes,
      'assets': assets,
    },
    target: target,
    androidAbi: androidAbi,
  );
  return AppUpdateCheckResult(
    currentVersion: current,
    latestVersion: version,
    hasUpdate: true,
    info: info,
  );
}

String? _extractReleaseTag(String html) {
  final match = RegExp(
    r'/releases/tag/(v[0-9A-Za-z][0-9A-Za-z._+\-]*)',
    caseSensitive: false,
  ).firstMatch(html);
  return match?.group(1);
}

String? _extractHtmlMetaContent(String html, String property) {
  final match = RegExp(
    r'''<meta[^>]+property=["']${RegExp.escape(property)}["'][^>]+content=["']([^"']*)''',
    caseSensitive: false,
  ).firstMatch(html);
  return match == null ? null : _decodeHtmlEntities(match.group(1)!);
}

List<Map<String, dynamic>> _parseReleasePageAssets(String html) {
  final assets = <Map<String, dynamic>>[];
  final pattern = RegExp(
    r'''<a\s+href=["']([^"']+/releases/download/[^"']+)["'][^>]*>([\s\S]*?)(?=<a\s+href=["']|$)''',
    caseSensitive: false,
  );
  for (final match in pattern.allMatches(html)) {
    final href = _decodeHtmlEntities(match.group(1)!);
    final block = match.group(2)!;
    final nameMatch = RegExp(
      r'''<span[^>]+class=["'][^"']*text-bold[^"']*["'][^>]*>([\s\S]*?)</span>''',
      caseSensitive: false,
    ).firstMatch(block);
    final name = nameMatch == null
        ? Uri.parse(href).pathSegments.last
        : _stripHtml(nameMatch.group(1)!);
    if (name.isEmpty) continue;
    final digest = RegExp(
      r'sha256:([0-9a-f]{64})',
      caseSensitive: false,
    ).firstMatch(block)?.group(1)?.toLowerCase();
    final url = href.startsWith('http')
        ? href
        : Uri.parse('https://github.com').resolve(href).toString();
    assets.add(<String, dynamic>{
      'name': name,
      'browser_download_url': url,
      if (digest != null) 'digest': 'sha256:$digest',
    });
  }
  return assets;
}

String _stripHtml(String raw) => _decodeHtmlEntities(
  raw
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim(),
);

String _decodeHtmlEntities(String raw) => raw
    .replaceAll('&amp;', '&')
    .replaceAll('&#x2F;', '/')
    .replaceAll('&#x2f;', '/')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&nbsp;', ' ');

bool _androidAbiMatches(String name, String? abi) {
  final normalized = abi?.trim().toLowerCase();
  if (normalized == null || normalized.isEmpty) return false;
  final aliases = switch (normalized) {
    'arm64-v8a' || 'aarch64' => const ['arm64-v8a', 'arm64', 'aarch64'],
    'armeabi-v7a' ||
    'armeabi' ||
    'arm' => const ['armeabi-v7a', 'armeabi', 'armv7'],
    'x86_64' || 'x86-64' || 'amd64' => const ['x86_64', 'x86-64', 'amd64'],
    'x86' || 'i686' => const ['x86', 'i686'],
    _ => [normalized],
  };
  return aliases.any(name.contains);
}

/// 下载 Release 里的 ZIP 更新包到指定目录，返回保存的完整路径。
Future<String> downloadAppUpdate({
  required AppUpdateInfo info,
  required http.Client client,
  required Directory directory,
  void Function(int received, int? total)? onProgress,
  Duration timeout = const Duration(seconds: 45),
}) async {
  final uri = Uri.tryParse(info.downloadUrl);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    throw const AppUpdateException('更新包下载地址无效，需要 HTTPS 链接。');
  }
  final name = _safeUpdateFileName(info, uri);
  try {
    await directory.create(recursive: true);
  } catch (_) {
    throw const AppUpdateException('无法创建更新包保存目录。');
  }
  final target = File(p.join(directory.path, name));
  final temporary = File('${target.path}.download');
  http.StreamedResponse response;
  try {
    final request = http.Request('GET', uri)
      ..headers.addAll({
        'Accept': 'application/octet-stream',
        'User-Agent': 'TR-Pixiv-updater',
      });
    response = await client.send(request).timeout(timeout);
  } on TimeoutException {
    throw const AppUpdateException('连接更新包下载地址超时，请稍后重试。');
  } on SocketException {
    throw const AppUpdateException('无法连接更新包下载地址，请检查网络或代理后重试。');
  } on http.ClientException {
    throw const AppUpdateException('下载更新包失败，请检查网络后重试。');
  }
  if (response.statusCode < 200 || response.statusCode >= 300) {
    await response.stream.drain<void>().catchError((_) {});
    throw AppUpdateException('下载更新包失败（HTTP ${response.statusCode}）。');
  }
  final total = response.contentLength;
  if (total != null && total > maxUpdateDownloadBytes) {
    await response.stream.drain<void>().catchError((_) {});
    throw const AppUpdateException('更新包超过 512 MB 的安全上限。');
  }
  IOSink? sink;
  try {
    sink = temporary.openWrite();
    var received = 0;
    await for (final chunk in response.stream.timeout(timeout)) {
      received += chunk.length;
      if (received > maxUpdateDownloadBytes) {
        throw const AppUpdateException('更新包超过 512 MB 的安全上限。');
      }
      sink.add(chunk);
      onProgress?.call(received, total);
    }
    await sink.flush();
    await sink.close();
    sink = null;
    if (await target.exists()) await target.delete();
    await temporary.rename(target.path);
  } on AppUpdateException {
    try {
      await sink?.close();
    } catch (_) {}
    try {
      if (await temporary.exists()) await temporary.delete();
    } catch (_) {}
    rethrow;
  } catch (_) {
    try {
      await sink?.close();
    } catch (_) {}
    try {
      if (await temporary.exists()) await temporary.delete();
    } catch (_) {}
    throw const AppUpdateException('下载更新包失败，请稍后重试。');
  }
  final expected = info.sha256?.trim().toLowerCase();
  if (expected != null && expected.isNotEmpty) {
    String? actual;
    try {
      actual = (await sha256.bind(target.openRead()).first).toString();
    } catch (_) {}
    if (actual != expected) {
      try {
        await target.delete();
      } catch (_) {}
      throw const AppUpdateException('更新包校验失败（SHA-256 不匹配），已删除下载文件。');
    }
  }
  return target.path;
}

Future<Directory> defaultUpdateDownloadDirectory() async {
  if (Platform.isWindows) {
    final root = File(Platform.resolvedExecutable).parent;
    final installUpdates = Directory(p.join(root.path, 'updates'));
    try {
      await installUpdates.create(recursive: true);
      return installUpdates;
    } catch (_) {
      // 安装目录不可写时继续使用用户数据目录，保证更新仍可下载。
    }
  }
  final support = await getApplicationSupportDirectory();
  return Directory(p.join(support.path, 'updates'));
}

Future<Directory> defaultUpdateExtractionDirectory(AppUpdateInfo info) async {
  // Windows 的原生更新程序需要把暂存文件移动到当前程序目录。
  // 放在同一磁盘可以避免跨卷移动失败，并让替换过程保持原子性。
  if (Platform.isWindows) {
    final root = File(Platform.resolvedExecutable).parent;
    try {
      return await _createEmptyUpdateStage(root);
    } catch (_) {
      // 安装到 Program Files 等只读目录时，程序目录无法创建暂存文件。
      // 用户目录通常可写，先完成解压，再由原生更新程序尝试替换程序文件。
      final support = await getApplicationSupportDirectory();
      final updates = Directory(p.join(support.path, 'updates'));
      await updates.create(recursive: true);
      return _createEmptyUpdateStage(updates);
    }
  }
  final support = await getApplicationSupportDirectory();
  return Directory(
    p.join(support.path, 'updates', 'TR-Pixiv-${info.version}-windows-x64'),
  );
}

Future<Directory> _createEmptyUpdateStage(Directory parent) async {
  final created = await parent.createTemp('.tr-pixiv-update-');
  // createTemp creates the directory immediately. Leave only the unique path
  // for the isolate so the final rename never has to replace a pre-existing
  // target directory on Windows.
  try {
    await created.delete(recursive: true);
    return Directory(created.path);
  } catch (_) {
    return created;
  }
}

/// 在后台 isolate 中自动解压已下载的更新包，返回解压后的目录。
Future<String> extractAppUpdateInBackground({
  required AppUpdateInfo info,
  required String archivePath,
}) async {
  final destination = await defaultUpdateExtractionDirectory(info);
  return Isolate.run(
    () => extractAppUpdateArchive(
      archivePath: archivePath,
      destinationPath: destination.path,
    ),
  );
}

/// 同步解压更新 ZIP。拒绝绝对路径、盘符与 `..` 目录穿越；先解压到临时目录，
/// 全部成功后再替换目标目录。
String extractAppUpdateArchive({
  required String archivePath,
  required String destinationPath,
}) {
  final archive = File(archivePath);
  if (!archive.existsSync()) {
    throw const AppUpdateException('更新包文件不存在，无法自动解压。');
  }
  if (archive.lengthSync() > maxUpdateDownloadBytes) {
    throw const AppUpdateException('更新包超过 512 MB 的安全上限。');
  }
  final Archive decoded;
  try {
    decoded = ZipDecoder().decodeBytes(archive.readAsBytesSync(), verify: true);
  } catch (_) {
    throw const AppUpdateException('更新包不是有效的 ZIP，无法自动解压。');
  }
  final target = Directory(destinationPath);
  final temp = Directory(
    '$destinationPath.extracting-${DateTime.now().microsecondsSinceEpoch}',
  );
  try {
    temp.createSync(recursive: true);
    var files = 0;
    var total = 0;
    for (final entry in decoded) {
      if (!entry.isFile) continue;
      files++;
      if (files > 10000) {
        throw const AppUpdateException('更新包文件数量过多，已停止解压。');
      }
      total += entry.size;
      if (total > maxExtractedUpdateBytes) {
        throw const AppUpdateException('更新包解压后超过 1 GB 的安全上限。');
      }
      final rawName = entry.name.replaceAll('\\', '/');
      final segments = rawName.split('/');
      if (rawName.isEmpty ||
          rawName.startsWith('/') ||
          RegExp(r'^[A-Za-z]:').hasMatch(rawName) ||
          segments.any((part) => part.isEmpty || part == '.' || part == '..')) {
        throw const AppUpdateException('更新包包含不安全的文件路径，已停止解压。');
      }
      final output = File(p.joinAll([temp.path, ...segments]));
      output.parent.createSync(recursive: true);
      final bytes = entry.readBytes();
      if (bytes == null) {
        throw AppUpdateException('更新包中的文件无法读取：${entry.name}');
      }
      output.writeAsBytesSync(bytes, flush: true);
    }
    if (files == 0) {
      throw const AppUpdateException('更新包里没有可解压的文件。');
    }
    if (target.existsSync()) target.deleteSync(recursive: true);
    Object? renameError;
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        temp.renameSync(target.path);
        renameError = null;
        break;
      } catch (error) {
        renameError = error;
        if (attempt < 3) sleep(Duration(milliseconds: 100 * (attempt + 1)));
      }
    }
    if (renameError != null) throw renameError;
    return target.path;
  } on AppUpdateException {
    _cleanupDirectory(temp);
    rethrow;
  } catch (error) {
    _cleanupDirectory(temp);
    throw AppUpdateException('自动解压更新包失败：$error');
  }
}

void _cleanupDirectory(Directory directory) {
  try {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  } catch (_) {}
}

String _safeUpdateFileName(AppUpdateInfo info, Uri uri) {
  var name = (info.fileName ?? '').trim();
  if (name.isEmpty) {
    name = Uri.decodeComponent(
      uri.pathSegments.isEmpty ? '' : uri.pathSegments.last,
    );
  }
  name = p.basename(name.replaceAll('\\', '/')).trim();
  name = name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_');
  if (name.isEmpty || name == '.' || name == '..') {
    name = 'TR-Pixiv-${info.version}-windows-x64.zip';
  }
  return name;
}

String? _nonEmpty(Object? value) {
  final text = value is Map || value is List ? '' : (value?.toString() ?? '');
  final trimmed = text.trim();
  return trimmed.isEmpty ? null : trimmed;
}
