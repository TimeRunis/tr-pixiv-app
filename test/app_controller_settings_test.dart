import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tr_pixiv/core/controllers/app_controller.dart';
import 'package:tr_pixiv/core/services/app_update.dart';
import 'package:tr_pixiv/core/services/credential_store.dart';
import 'package:tr_pixiv/data/pixiv_cache.dart';

import 'support/fake_pixiv_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('缓存大小与自定义文件夹会持久化，并在下次启动时恢复和迁移', () async {
    final root = await Directory.systemTemp.createTemp('tr_settings_cache_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final defaultDirectory = Directory(p.join(root.path, 'default'));
    final customDirectory = Directory(p.join(root.path, 'custom'));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cache = PixivCache.forDirectory(defaultDirectory);
    final controller = AppController(
      api: FakePixivApi(),
      credentials: MemoryCredentialStore(),
      prefs: prefs,
      cache: cache,
    );
    await controller.initialize();
    expect(controller.cacheImageLimitMb, 0);
    expect(controller.cacheUgoiraLimitMb, 0);

    final bytes = Uint8List.fromList([1, 2, 3, 4]);
    await cache.writeImage('https://i.pximg.net/migrate.jpg', bytes);
    await controller.setCacheLimits(imageMegabytes: 1, ugoiraMegabytes: 2);
    expect(cache.imageLimit, 1024 * 1024);
    expect(cache.ugoiraLimit, 2 * 1024 * 1024);
    expect(prefs.getInt(AppController.cacheImageLimitKey), 1);
    expect(prefs.getInt(AppController.cacheUgoiraLimitKey), 2);

    final moved = await controller.relocateCacheDirectory(customDirectory.path);
    expect(moved.changed, isTrue);
    expect(moved.files, 1);
    expect(
      prefs.getString(AppController.cacheDirectoryKey),
      cache.directory!.path,
    );
    controller.dispose();

    final nextCache = PixivCache.forDirectory(defaultDirectory);
    final next = AppController(
      api: FakePixivApi(),
      credentials: MemoryCredentialStore(),
      prefs: prefs,
      cache: nextCache,
    );
    await next.initialize();
    expect(p.equals(next.cacheDirectoryPath!, customDirectory.path), isTrue);
    expect(next.cacheImageLimitMb, 1);
    expect(next.cacheUgoiraLimitMb, 2);
    expect(await nextCache.readImage('https://i.pximg.net/migrate.jpg'), bytes);
    next.dispose();
  });

  test('更新设置持久化；到期才检查，自动下载后自动解压', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var checks = 0;
    var downloads = 0;
    var extracts = 0;
    const result = AppUpdateCheckResult(
      currentVersion: appVersion,
      latestVersion: '1.0.1',
      hasUpdate: true,
      info: AppUpdateInfo(
        version: '1.0.1',
        downloadUrl: 'https://example.com/update.zip',
        releaseUrl:
            'https://github.com/TimeRunis/tr-pixiv-app/releases/tag/v1.0.1',
      ),
    );
    final controller = AppController(
      api: FakePixivApi(),
      credentials: MemoryCredentialStore(),
      prefs: prefs,
      updateChecker: () async {
        checks++;
        return result;
      },
      updateDownloader: (info, onProgress) async {
        downloads++;
        onProgress(10, 20);
        onProgress(20, 20);
        return r'C:\Temp\update.zip';
      },
      updateExtractor: (info, archivePath) async {
        extracts++;
        expect(archivePath, r'C:\Temp\update.zip');
        return r'C:\Temp\TR-Pixiv-1.0.1-windows-x64';
      },
      updateApplier: (path) async {
        expect(path, r'C:\Temp\TR-Pixiv-1.0.1-windows-x64');
      },
    );
    await controller.initialize();
    expect(controller.autoDownloadUpdates, isFalse);
    expect(controller.updateCheckFrequency, UpdateCheckFrequency.daily);

    await controller.setAutoDownloadUpdates(true);
    await controller.setUpdateCheckFrequency(UpdateCheckFrequency.monthly);
    await controller.checkForUpdatesIfDue();
    for (var i = 0; i < 200; i++) {
      if (!controller.updateDownloading &&
          !controller.updateExtracting &&
          controller.extractedUpdatePath != null) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(checks, 1);
    expect(downloads, 1);
    expect(extracts, 1);
    expect(controller.updateResult?.hasUpdate, isTrue);
    expect(controller.downloadedUpdatePath, r'C:\Temp\update.zip');
    expect(
      controller.extractedUpdatePath,
      r'C:\Temp\TR-Pixiv-1.0.1-windows-x64',
    );
    expect(controller.updateExtractError, isNull);
    expect(controller.lastUpdateCheck, isNotNull);

    // 刚检查过，按「每月」频率不应在下次启动时立即重复检查。
    await controller.checkForUpdatesIfDue();
    expect(checks, 1);
    controller.dispose();

    final next = AppController(
      api: FakePixivApi(),
      credentials: MemoryCredentialStore(),
      prefs: prefs,
    );
    await next.initialize();
    expect(next.autoDownloadUpdates, isTrue);
    expect(next.updateCheckFrequency, UpdateCheckFrequency.monthly);
    next.dispose();
  });

  test('默认图片画质默认为标准，切到原图后会持久化', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = AppController(
      api: FakePixivApi(),
      credentials: MemoryCredentialStore(),
      prefs: prefs,
    );
    await first.initialize();
    expect(first.defaultOriginalImage, isFalse);
    await first.setDefaultOriginalImage(true);
    expect(first.prefs.getBool(AppController.defaultOriginalImageKey), isTrue);
    first.dispose();

    final next = AppController(
      api: FakePixivApi(),
      credentials: MemoryCredentialStore(),
      prefs: prefs,
    );
    await next.initialize();
    expect(next.defaultOriginalImage, isTrue);
    next.dispose();
  });
}
