import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/services/network_proxy.dart';
import 'models.dart';
import 'pixiv_client.dart';

/// 磁盘缓存用量快照。
class CacheStats {
  const CacheStats({
    this.imageBytes = 0,
    this.imageFiles = 0,
    this.ugoiraBytes = 0,
    this.ugoiraFiles = 0,
  });

  final int imageBytes;
  final int imageFiles;
  final int ugoiraBytes;
  final int ugoiraFiles;

  int get totalBytes => imageBytes + ugoiraBytes;
  int get totalFiles => imageFiles + ugoiraFiles;

  static const empty = CacheStats();
}

class CacheMigrationResult {
  const CacheMigrationResult({
    required this.files,
    required this.bytes,
    required this.changed,
  });

  final int files;
  final int bytes;
  final bool changed;
}

class CacheMigrationException implements Exception {
  const CacheMigrationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 图片与 Ugoira 帧包的持久磁盘缓存。
///
/// 按最近最少使用（LRU）在超限时清理旧文件；所有读写失败都会被吞掉并当作
/// 缓存未命中处理，缓存永远不应阻断正常浏览。
class PixivCache {
  PixivCache._(this._root, {required int imageLimit, required int ugoiraLimit})
    : _imageLimit = imageLimit < 0 ? 0 : imageLimit,
      _ugoiraLimit = ugoiraLimit < 0 ? 0 : ugoiraLimit;

  factory PixivCache.disabled() =>
      PixivCache._(null, imageLimit: 0, ugoiraLimit: 0);

  /// 测试或自定义存储目录。目录会在首次写入时自动创建。
  factory PixivCache.forDirectory(
    Directory directory, {
    int imageLimit = defaultImageLimit,
    int ugoiraLimit = defaultUgoiraLimit,
  }) =>
      PixivCache._(directory, imageLimit: imageLimit, ugoiraLimit: ugoiraLimit);

  /// 0 表示不限制大小。
  static const defaultImageLimit = 0;
  static const defaultUgoiraLimit = 0;
  static const _imageKind = 'images';
  static const _ugoiraKind = 'ugoira';

  Directory? _root;
  int _imageLimit;
  int _ugoiraLimit;
  final Map<String, int> _knownBytes = {};

  bool get enabled => _root != null;
  Directory? get directory => _root;
  int get imageLimit => _imageLimit;
  int get ugoiraLimit => _ugoiraLimit;

  /// 更新大小上限。0 表示不限制；清理由调用方通过 [prune] 触发。
  void setLimits({required int imageLimit, required int ugoiraLimit}) {
    _imageLimit = imageLimit < 0 ? 0 : imageLimit;
    _ugoiraLimit = ugoiraLimit < 0 ? 0 : ugoiraLimit;
    _knownBytes.clear();
  }

  /// 初始化时直接切换目录，不迁移文件（持久化目录在启动时使用）。
  Future<void> useDirectory(Directory directory) async {
    if (_root == null) {
      throw const CacheMigrationException('当前环境未启用磁盘缓存。');
    }
    try {
      await directory.create(recursive: true);
    } catch (error) {
      throw CacheMigrationException('无法使用缓存文件夹：$error');
    }
    _root = Directory(p.normalize(directory.absolute.path));
    _knownBytes.clear();
  }

  /// 把已有缓存迁移到新文件夹；全部复制成功后才切换并清理旧目录。
  ///
  /// 目标里已经存在同名文件时保留目标文件，不覆盖内容。复制中途失败会
  /// 删除本次新建的目标文件并保留原缓存，不会丢数据。
  Future<CacheMigrationResult> relocate(Directory destination) async {
    final source = _root;
    if (source == null) {
      throw const CacheMigrationException('当前环境未启用磁盘缓存。');
    }
    final sourcePath = p.normalize(source.absolute.path);
    final targetPath = p.normalize(destination.absolute.path);
    bool same(String a, String b) =>
        Platform.isWindows ? a.toLowerCase() == b.toLowerCase() : a == b;
    bool within(String parent, String child) =>
        p.isWithin(parent, child) ||
        p.isWithin(
          Platform.isWindows ? parent.toLowerCase() : parent,
          Platform.isWindows ? child.toLowerCase() : child,
        );
    if (same(sourcePath, targetPath)) {
      return const CacheMigrationResult(files: 0, bytes: 0, changed: false);
    }
    if (within(sourcePath, targetPath) || within(targetPath, sourcePath)) {
      throw const CacheMigrationException('新缓存文件夹不能与当前文件夹相互包含。');
    }
    final target = Directory(targetPath);
    try {
      await target.create(recursive: true);
    } catch (error) {
      throw CacheMigrationException('无法创建新的缓存文件夹：$error');
    }
    if (!await target.exists()) {
      throw const CacheMigrationException('无法创建新的缓存文件夹。');
    }

    final created = <File>[];
    var files = 0;
    var bytes = 0;
    try {
      for (final kind in const [_imageKind, _ugoiraKind]) {
        final extension = kind == _imageKind ? '.img' : '.zip';
        final from = Directory(p.join(sourcePath, kind));
        if (!await from.exists()) continue;
        final to = Directory(p.join(targetPath, kind));
        await to.create(recursive: true);
        await for (final entity in from.list(followLinks: false)) {
          if (entity is! File || !entity.path.endsWith(extension)) continue;
          final file = File(p.join(to.path, p.basename(entity.path)));
          if (!await file.exists()) {
            await entity.copy(file.path);
            created.add(file);
          }
          files++;
          bytes += await file.length();
        }
      }
    } catch (error) {
      for (final file in created) {
        try {
          await file.delete();
        } catch (_) {}
      }
      throw CacheMigrationException('迁移缓存失败，原缓存仍保留：$error');
    }

    _root = target;
    _knownBytes.clear();
    // 全部复制成功后再尽力清理旧文件。
    for (final kind in const [_imageKind, _ugoiraKind]) {
      final extension = kind == _imageKind ? '.img' : '.zip';
      final from = Directory(p.join(sourcePath, kind));
      try {
        if (!await from.exists()) continue;
        await for (final entity in from.list(followLinks: false)) {
          if (entity is File && entity.path.endsWith(extension)) {
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
        if (await from.list().isEmpty) await from.delete();
      } catch (_) {}
    }
    try {
      final oldRoot = Directory(sourcePath);
      if (await oldRoot.exists() && await oldRoot.list().isEmpty) {
        await oldRoot.delete();
      }
    } catch (_) {}
    return CacheMigrationResult(files: files, bytes: bytes, changed: true);
  }

  /// 打开系统的应用缓存目录。无法取得目录时退化为无缓存模式。
  static Future<PixivCache> open() async {
    try {
      final base = await getApplicationCacheDirectory();
      final directory = Directory(p.join(base.path, 'pixiv_cache'));
      await directory.create(recursive: true);
      return PixivCache._(
        directory,
        imageLimit: defaultImageLimit,
        ugoiraLimit: defaultUgoiraLimit,
      );
    } catch (_) {
      return PixivCache.disabled();
    }
  }

  Directory? _kindDirectory(String kind) {
    final root = _root;
    return root == null ? null : Directory(p.join(root.path, kind));
  }

  String _keyHash(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  String _ugoiraKey(String artworkId, UgoiraMeta meta) {
    final frameSignature = meta.frames
        .map((frame) => '${frame.file}:${frame.delayMs}')
        .join(',');
    return '$artworkId|${meta.zipUrl}|$frameSignature';
  }

  Future<File?> _fileFor(String kind, String key, String extension) async {
    final directory = _kindDirectory(kind);
    if (directory == null || !enabled) return null;
    try {
      await directory.create(recursive: true);
      return File(p.join(directory.path, '${_keyHash(key)}.$extension'));
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _read(String kind, String key, String extension) async {
    final file = await _fileFor(kind, key, extension);
    if (file == null) return null;
    try {
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      // 命中时更新访问时间，供 LRU 清理使用。
      unawaited(file.setLastModified(DateTime.now()).catchError((_) {}));
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _write(
    String kind,
    String key,
    String extension,
    Uint8List bytes,
  ) async {
    if (bytes.isEmpty) return false;
    final file = await _fileFor(kind, key, extension);
    if (file == null) return false;
    final temp = File(
      '${file.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await temp.writeAsBytes(bytes, flush: true);
      if (await file.exists()) await file.delete();
      await temp.rename(file.path);
      final limit = kind == _imageKind ? imageLimit : ugoiraLimit;
      var known = _knownBytes[kind];
      if (known == null) {
        final current = await _fileStats(
          kind,
          kind == _imageKind ? '.img' : '.zip',
        );
        known = current.$1;
      }
      known += bytes.length;
      if (limit > 0 && known > limit) {
        await _prune(kind, limit);
      } else {
        _knownBytes[kind] = known;
      }
      return true;
    } catch (_) {
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {}
      return false;
    }
  }

  Future<Uint8List?> readImage(String url) => _read(_imageKind, url, 'img');

  Future<bool> hasImage(String url) async {
    final file = await _fileFor(_imageKind, url, 'img');
    if (file == null) return false;
    try {
      if (!await file.exists() || await file.length() == 0) return false;
      unawaited(file.setLastModified(DateTime.now()).catchError((_) {}));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> writeImage(String url, Uint8List bytes) =>
      _write(_imageKind, url, 'img', bytes);

  Future<Uint8List?> readUgoira(String artworkId, UgoiraMeta meta) =>
      _read(_ugoiraKind, _ugoiraKey(artworkId, meta), 'zip');

  Future<bool> writeUgoira(
    String artworkId,
    UgoiraMeta meta,
    Uint8List zipBytes,
  ) => _write(_ugoiraKind, _ugoiraKey(artworkId, meta), 'zip', zipBytes);

  Future<CacheStats> stats() async {
    final images = await _fileStats(_imageKind, '.img');
    final ugoira = await _fileStats(_ugoiraKind, '.zip');
    return CacheStats(
      imageBytes: images.$1,
      imageFiles: images.$2,
      ugoiraBytes: ugoira.$1,
      ugoiraFiles: ugoira.$2,
    );
  }

  Future<(int, int)> _fileStats(String kind, String extension) async {
    final directory = _kindDirectory(kind);
    if (directory == null) return (0, 0);
    var bytes = 0;
    var count = 0;
    try {
      if (!await directory.exists()) return (0, 0);
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File || !entity.path.endsWith(extension)) continue;
        try {
          bytes += await entity.length();
          count++;
        } catch (_) {}
      }
    } catch (_) {}
    return (bytes, count);
  }

  Future<void> clearImages() => _clear(_imageKind);

  Future<void> clearUgoira() => _clear(_ugoiraKind);

  Future<void> clearAll() async {
    await clearImages();
    await clearUgoira();
  }

  Future<void> _clear(String kind) async {
    final directory = _kindDirectory(kind);
    if (directory == null) return;
    try {
      if (!await directory.exists()) return;
      await for (final entity in directory.list(followLinks: false)) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
    _knownBytes.remove(kind);
  }

  /// 按上限清理最久未使用的文件，保留约 90% 的容量。
  Future<void> prune() async {
    await _prune(_imageKind, imageLimit);
    await _prune(_ugoiraKind, ugoiraLimit);
  }

  Future<void> _prune(String kind, int limit) async {
    final directory = _kindDirectory(kind);
    if (directory == null || limit <= 0) return;
    final extension = kind == _imageKind ? '.img' : '.zip';
    final entries = <(File, int, DateTime)>[];
    var total = 0;
    try {
      if (!await directory.exists()) {
        _knownBytes[kind] = 0;
        return;
      }
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File || !entity.path.endsWith(extension)) continue;
        try {
          final stat = await entity.stat();
          entries.add((entity, stat.size, stat.modified));
          total += stat.size;
        } catch (_) {}
      }
    } catch (_) {
      return;
    }
    if (total <= limit) {
      _knownBytes[kind] = total;
      return;
    }
    entries.sort((a, b) => a.$3.compareTo(b.$3));
    final target = (limit * 0.9).round();
    for (final entry in entries) {
      if (total <= target) break;
      try {
        await entry.$1.delete();
        total -= entry.$2;
      } catch (_) {}
    }
    _knownBytes[kind] = total;
  }
}

typedef PixivImageFetcher = Future<Uint8List> Function(
  Uri uri,
  Map<String, String> headers,
);

/// 负责“内存去重 → 磁盘缓存 → 网络”的图片加载流水线。
class PixivImageService {
  PixivImageService({required this.cache, this.fetcher, this.clientFactory});

  final PixivCache cache;
  final PixivImageFetcher? fetcher;
  final http.Client Function({String? proxyUrl})? clientFactory;
  final Map<String, Future<Uint8List>> _inflight = {};
  http.Client? _client;
  String? _proxyUrl;

  Future<bool> hasCachedImage(String url) => cache.hasImage(url);

  Future<Uint8List> load(
    String url, {
    Map<String, String> headers = pixivImageHeaders,
    int maxBytes = 48 * 1024 * 1024,
    bool forceRefresh = false,
  }) {
    if (!forceRefresh) {
      final pending = _inflight[url];
      if (pending != null) return pending;
    }
    final future = _load(
      url,
      headers: headers,
      maxBytes: maxBytes,
      forceRefresh: forceRefresh,
    );
    if (!forceRefresh) _inflight[url] = future;
    future.whenComplete(() {
      if (identical(_inflight[url], future)) _inflight.remove(url);
    }).ignore();
    return future;
  }

  Future<Uint8List> _load(
    String url, {
    required Map<String, String> headers,
    required int maxBytes,
    required bool forceRefresh,
  }) async {
    if (!forceRefresh) {
      final cached = await cache.readImage(url);
      if (cached != null) return cached;
    }
    final bytes = await _download(url, headers: headers, maxBytes: maxBytes);
    if (bytes.isEmpty) throw Exception('图片内容为空。');
    await cache.writeImage(url, bytes);
    return bytes;
  }

  Future<Uint8List> _download(
    String url, {
    required Map<String, String> headers,
    required int maxBytes,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.scheme == 'https' || uri.scheme == 'http') ||
        uri.host.isEmpty) {
      throw Exception('图片地址无效。');
    }
    final fetcher = this.fetcher;
    if (fetcher != null) {
      final bytes = await fetcher(uri, headers);
      if (bytes.length > maxBytes) throw Exception('图片超过大小上限。');
      return bytes;
    }
    final client = clientFactory != null
        ? clientFactory!(proxyUrl: _proxyUrl)
        : (_client ??= createProxiedHttpClient(proxyUrl: _proxyUrl));
    try {
      final response = await client
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 35));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('图片请求失败（HTTP ${response.statusCode}）', uri: uri);
      }
      if (response.bodyBytes.length > maxBytes) {
        throw HttpException('图片超过大小上限。', uri: uri);
      }
      return response.bodyBytes;
    } catch (_) {
      rethrow;
    }
  }

  void setProxy(String? proxyUrl) {
    if (_proxyUrl == proxyUrl) return;
    _proxyUrl = proxyUrl;
    _client?.close();
    _client = null;
  }

  void close() {
    _client?.close();
    _client = null;
  }
}

/// 基于 [PixivImageService] 的 ImageProvider，让 `ResizeImage` 与 Flutter
/// 的内存图片缓存可以直接命中磁盘缓存中的字节。
class PixivCacheImage extends ImageProvider<PixivCacheImage> {
  const PixivCacheImage(
    this.url, {
    required this.imageService,
    this.headers = pixivImageHeaders,
  });

  final String url;
  final PixivImageService imageService;
  final Map<String, String> headers;

  @override
  Future<PixivCacheImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<PixivCacheImage>(this);

  @override
  ImageStreamCompleter loadImage(
    PixivCacheImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key, decode),
      scale: 1,
      debugLabel: 'PixivCacheImage("${key.url}")',
    );
  }

  Future<ui.Codec> _loadAsync(
    PixivCacheImage key,
    ImageDecoderCallback decode,
  ) async {
    try {
      final bytes = await key.imageService.load(key.url, headers: key.headers);
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      return await decode(buffer);
    } catch (_) {
      PaintingBinding.instance.imageCache.evict(key);
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is PixivCacheImage &&
      other.url == url &&
      identical(other.imageService, imageService) &&
      mapEquals(other.headers, headers);

  @override
  int get hashCode => Object.hash(url, imageService);
}
