import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:tr_pixiv/data/models.dart';
import 'package:tr_pixiv/data/pixiv_cache.dart';

import 'support/fixtures.dart';

Uint8List _bytes(int length, [int seed = 1]) =>
    Uint8List.fromList(List.generate(length, (index) => (index + seed) % 251));

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('tr_pixiv_cache_test_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
  });

  group('PixivCache', () {
    test('图片与 Ugoira 分别写入、读取、统计和清理', () async {
      final cache = PixivCache.forDirectory(directory);
      final image = _bytes(64, 3);
      final zip = _bytes(128, 7);
      final meta = UgoiraMeta.fromJson(sampleUgoiraMetaJson());

      expect(await cache.readImage('https://i.pximg.net/a.jpg'), isNull);
      expect(
        await cache.writeImage('https://i.pximg.net/a.jpg', image),
        isTrue,
      );
      expect(await cache.readImage('https://i.pximg.net/a.jpg'), image);
      expect(await cache.writeUgoira('1001', meta, zip), isTrue);
      expect(await cache.readUgoira('1001', meta), zip);

      final stats = await cache.stats();
      expect(stats.imageFiles, 1);
      expect(stats.imageBytes, 64);
      expect(stats.ugoiraFiles, 1);
      expect(stats.ugoiraBytes, 128);
      expect(stats.totalFiles, 2);
      expect(stats.totalBytes, 192);

      // 帧时长或 zip 地址改变时缓存键失效，避免使用过期帧包。
      final changedMeta = UgoiraMeta(
        frames: const [UgoiraFrameInfo(file: '000000.jpg', delayMs: 999)],
        zipUrl: meta.zipUrl,
        previewUrl: meta.previewUrl,
        mimeType: meta.mimeType,
      );
      expect(await cache.readUgoira('1001', changedMeta), isNull);

      await cache.clearImages();
      var after = await cache.stats();
      expect(after.imageFiles, 0);
      expect(after.ugoiraFiles, 1);
      expect(await cache.readUgoira('1001', meta), zip);

      await cache.clearUgoira();
      after = await cache.stats();
      expect(after.totalFiles, 0);
      expect(after.totalBytes, 0);
      expect(await cache.writeImage('empty', Uint8List(0)), isFalse);
    });

    test('超出容量上限后按最久未使用顺序清理', () async {
      final cache = PixivCache.forDirectory(
        directory,
        imageLimit: 10,
        ugoiraLimit: 20,
      );
      await cache.writeImage('old', _bytes(6, 1));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await cache.writeImage('middle', _bytes(6, 2));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await cache.writeImage('new', _bytes(6, 3));
      await cache.prune();

      expect(await cache.readImage('old'), isNull);
      expect(await cache.readImage('middle'), isNull);
      expect(await cache.readImage('new'), _bytes(6, 3));
      expect((await cache.stats()).imageBytes, 6);
    });

    test('禁用模式不会创建文件或影响流程', () async {
      final cache = PixivCache.disabled();
      expect(cache.enabled, isFalse);
      expect(
        await cache.writeImage('https://i.pximg.net/a.jpg', _bytes(4)),
        isFalse,
      );
      expect(await cache.readImage('https://i.pximg.net/a.jpg'), isNull);
      final stats = await cache.stats();
      expect(stats.totalFiles, 0);
      await cache.prune();
      await cache.clearAll();
    });
  });

  group('PixivImageService', () {
    test('首次加载走网络并写盘，之后命中磁盘缓存不再请求', () async {
      final cache = PixivCache.forDirectory(directory);
      var calls = 0;
      Map<String, String>? seenHeaders;
      final service = PixivImageService(
        cache: cache,
        fetcher: (uri, headers) async {
          calls++;
          seenHeaders = headers;
          return _bytes(40, calls);
        },
      );
      final url = 'https://i.pximg.net/cached.jpg';
      final first = await service.load(url);
      expect(first, _bytes(40, 1));
      expect(calls, 1);
      expect(seenHeaders?['Referer'], 'https://www.pixiv.net/');

      final second = await service.load(url);
      expect(second, _bytes(40, 1));
      expect(calls, 1);
      expect((await cache.stats()).imageFiles, 1);

      final refreshed = await service.load(url, forceRefresh: true);
      expect(refreshed, _bytes(40, 2));
      expect(calls, 2);
      expect(await cache.readImage(url), _bytes(40, 2));
    });

    test('并发请求同一 URL 只下载一次', () async {
      final cache = PixivCache.forDirectory(directory);
      var calls = 0;
      final completer = Completer<Uint8List>();
      final service = PixivImageService(
        cache: cache,
        fetcher: (uri, headers) {
          calls++;
          return completer.future;
        },
      );
      final url = 'https://i.pximg.net/concurrent.jpg';
      final first = service.load(url);
      final second = service.load(url);
      completer.complete(_bytes(12, 4));
      expect(await first, _bytes(12, 4));
      expect(await second, _bytes(12, 4));
      expect(calls, 1);
    });

    test('切换代理后新建客户端并传入规范化协议地址', () async {
      final cache = PixivCache.forDirectory(directory);
      final proxies = <String?>[];
      final service = PixivImageService(
        cache: cache,
        clientFactory: ({String? proxyUrl}) {
          proxies.add(proxyUrl);
          return MockClient(
            (request) async => http.Response.bytes(_bytes(8), 200),
          );
        },
      );
      service.setProxy('socks5://127.0.0.1:7890');
      await service.load('https://i.pximg.net/proxied.jpg');
      expect(proxies, ['socks5://127.0.0.1:7890']);

      service.setProxy('http://127.0.0.1:7897');
      await service.load('https://i.pximg.net/proxied-2.jpg');
      expect(proxies, ['socks5://127.0.0.1:7890', 'http://127.0.0.1:7897']);
      service.close();
    });

    test('网络错误不会写入缓存，之后仍可重试', () async {
      final cache = PixivCache.forDirectory(directory);
      var calls = 0;
      final service = PixivImageService(
        cache: cache,
        fetcher: (uri, headers) async {
          calls++;
          if (calls == 1) throw const SocketException('offline');
          return _bytes(8, 5);
        },
      );
      await expectLater(
        service.load('https://i.pximg.net/retry.jpg'),
        throwsA(isA<SocketException>()),
      );
      expect((await cache.stats()).imageFiles, 0);
      expect(await service.load('https://i.pximg.net/retry.jpg'), _bytes(8, 5));
      expect(calls, 2);
    });
  });

  test('缓存默认不限制；用户设置上限后立即清理超出部分', () async {
    final cache = PixivCache.forDirectory(directory);
    expect(cache.imageLimit, 0);
    expect(cache.ugoiraLimit, 0);
    for (var i = 0; i < 3; i++) {
      expect(await cache.writeImage('img-$i', _bytes(6, i)), isTrue);
    }
    expect((await cache.stats()).imageFiles, 3);

    cache.setLimits(imageLimit: 10, ugoiraLimit: 20);
    await cache.prune();
    final pruned = await cache.stats();
    expect(pruned.imageBytes, lessThanOrEqualTo(10));
    expect(pruned.imageFiles, lessThan(3));

    cache.setLimits(imageLimit: 0, ugoiraLimit: 0);
    for (var i = 3; i < 8; i++) {
      await cache.writeImage('img-$i', _bytes(6, i));
    }
    expect((await cache.stats()).imageBytes, greaterThan(10));
  });

  test('更改缓存文件夹会迁移图片与 Ugoira，成功后读写新目录', () async {
    final cache = PixivCache.forDirectory(directory);
    final meta = UgoiraMeta.fromJson(sampleUgoiraMetaJson());
    final image = _bytes(64, 3);
    final zip = _bytes(128, 7);
    await cache.writeImage('https://i.pximg.net/a.jpg', image);
    await cache.writeUgoira('1001', meta, zip);

    final target = await Directory.systemTemp.createTemp(
      'tr_pixiv_cache_target_',
    );
    addTearDown(() async {
      if (await target.exists()) await target.delete(recursive: true);
    });
    final result = await cache.relocate(target);
    expect(result.changed, isTrue);
    expect(result.files, 2);
    expect(result.bytes, 192);
    expect(p.equals(cache.directory!.path, target.path), isTrue);
    expect(await cache.readImage('https://i.pximg.net/a.jpg'), image);
    expect(await cache.readUgoira('1001', meta), zip);
    expect((await cache.stats()).totalFiles, 2);
    expect(await Directory(p.join(directory.path, 'images')).exists(), isFalse);
    expect(await Directory(p.join(directory.path, 'ugoira')).exists(), isFalse);

    await cache.writeImage('https://i.pximg.net/new.jpg', _bytes(32, 5));
    expect(await Directory(p.join(target.path, 'images')).list().length, 2);
    final same = await cache.relocate(target);
    expect(same.changed, isFalse);
  });
}
