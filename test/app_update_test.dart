import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:tr_pixiv/core/services/app_update.dart';

void main() {
  test('版本号规范化、比较与更新检查频率', () {
    expect(normalizeAppVersion('v1.2.3+5'), '1.2.3');
    expect(compareAppVersions('1.0.1', '1.0.0'), greaterThan(0));
    expect(compareAppVersions('1.0.0', '1.0.0+3'), 0);
    expect(compareAppVersions('1.2', '1.2.0'), 0);
    expect(compareAppVersions('0.9.9', '1.0.0'), lessThan(0));
    expect(
      () => compareAppVersions('invalid', '1.0.0'),
      throwsA(isA<AppUpdateException>()),
    );

    final now = DateTime(2026, 1, 10, 12);
    expect(UpdateCheckFrequency.everyLaunch.isDue(now, now), isTrue);
    expect(UpdateCheckFrequency.never.isDue(null, now), isFalse);
    expect(UpdateCheckFrequency.daily.isDue(null, now), isTrue);
    expect(
      UpdateCheckFrequency.daily.isDue(
        now.subtract(const Duration(hours: 23)),
        now,
      ),
      isFalse,
    );
    expect(
      UpdateCheckFrequency.daily.isDue(
        now.subtract(const Duration(hours: 24)),
        now,
      ),
      isTrue,
    );
    expect(
      UpdateCheckFrequency.weekly.isDue(
        now.subtract(const Duration(days: 6)),
        now,
      ),
      isFalse,
    );
    expect(
      UpdateCheckFrequency.weekly.isDue(
        now.subtract(const Duration(days: 7)),
        now,
      ),
      isTrue,
    );
  });

  test('解析 GitHub Release：选取 Windows ZIP 资产与 digest', () {
    final info = parseGithubReleaseInfo({
      'tag_name': 'v1.2.0',
      'html_url':
          'https://github.com/TimeRunis/tr-pixiv-app/releases/tag/v1.2.0',
      'body': '修复若干问题',
      'assets': [
        {
          'name': 'checksums.txt',
          'browser_download_url':
              'https://github.com/example/app/checksums.txt',
        },
        {
          'name': 'TR-Pixiv-1.2.0-windows-x64.zip',
          'browser_download_url':
              'https://github.com/example/app/TR-Pixiv-1.2.0-windows-x64.zip',
          'digest': 'sha256:ABCDEF0123',
        },
      ],
    });
    expect(info.version, '1.2.0');
    expect(
      info.downloadUrl,
      'https://github.com/example/app/TR-Pixiv-1.2.0-windows-x64.zip',
    );
    expect(info.releaseUrl, contains('/releases/tag/v1.2.0'));
    expect(info.notes, '修复若干问题');
    expect(info.sha256, 'abcdef0123');
    expect(info.fileName, 'TR-Pixiv-1.2.0-windows-x64.zip');

    expect(
      () =>
          parseGithubReleaseInfo({'tag_name': 'v1.2.0', 'assets': <Object>[]}),
      throwsA(isA<AppUpdateException>()),
    );
  });

  test('Android 更新按设备 ABI 选择 APK', () {
    final info = parseGithubReleaseInfo(
      {
        'tag_name': 'v1.3.0',
        'assets': [
          {
            'name': 'TR-Pixiv-1.3.0-android-x86_64.apk',
            'browser_download_url': 'https://example.com/x86.apk',
          },
          {
            'name': 'TR-Pixiv-1.3.0-android-arm64-v8a.apk',
            'browser_download_url': 'https://example.com/arm64.apk',
          },
        ],
      },
      target: AppUpdateTarget.android,
      androidAbi: 'arm64-v8a',
    );
    expect(info.fileName, contains('arm64-v8a'));
    expect(info.downloadUrl, 'https://example.com/arm64.apk');
  });

  test('只通过固定的 GitHub Release API 检查更新', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'tag_name': 'v1.0.1',
            'html_url':
                'https://github.com/TimeRunis/tr-pixiv-app/releases/tag/v1.0.1',
            'body': '新功能',
            'assets': [
              {
                'name': 'TR-Pixiv-1.0.1-windows-x64.zip',
                'browser_download_url':
                    'https://github.com/TimeRunis/tr-pixiv-app/releases/download/v1.0.1/TR-Pixiv-1.0.1-windows-x64.zip',
              },
            ],
          }),
        ),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final newer = await checkForAppUpdate(
      client: client,
      currentVersion: '1.0.0',
    );
    expect(captured.url.toString(), appUpdateApiUrl);
    expect(captured.url.host, 'api.github.com');
    expect(captured.url.path, '/repos/TimeRunis/tr-pixiv-app/releases/latest');
    expect(captured.headers['Accept'], 'application/vnd.github+json');
    expect(captured.headers['X-GitHub-Api-Version'], '2022-11-28');
    expect(captured.headers['User-Agent'], 'TR-Pixiv/1.0.0');
    expect(newer.hasUpdate, isTrue);
    expect(newer.latestVersion, '1.0.1');
    expect(newer.info?.notes, '新功能');

    final same = await checkForAppUpdate(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'tag_name': 'v1.0.0', 'assets': <Object>[]}),
          200,
        ),
      ),
      currentVersion: '1.0.0',
    );
    expect(same.hasUpdate, isFalse);
    expect(same.info, isNull);
  });

  test('GitHub Release 错误映射：无发布、请求受限与错误内容', () async {
    await expectLater(
      checkForAppUpdate(
        client: MockClient((_) async => http.Response('not found', 404)),
      ),
      throwsA(
        isA<AppUpdateException>().having(
          (error) => error.message,
          'message',
          contains('还没有可用的 Release'),
        ),
      ),
    );
    await expectLater(
      checkForAppUpdate(
        client: MockClient((_) async => http.Response('rate limit', 403)),
      ),
      throwsA(
        isA<AppUpdateException>().having(
          (error) => error.message,
          'message',
          contains('请求受限'),
        ),
      ),
    );
    await expectLater(
      checkForAppUpdate(
        client: MockClient((_) async => http.Response('not json', 200)),
      ),
      throwsA(isA<AppUpdateException>()),
    );
  });

  test('GitHub API 限流时从 Release 页面读取 Android 资产', () async {
    final digest = 'a' * 64;
    final client = MockClient((request) async {
      if (request.url == Uri.parse(appUpdateApiUrl)) {
        return http.Response('rate limit', 429);
      }
      if (request.url == Uri.parse(appUpdateReleasesUrl)) {
        return http.Response(
          '<meta property="og:url" content="/TimeRunis/tr-pixiv-app/releases/tag/v1.0.2">'
          '<meta property="og:description" content="页面更新说明">',
          200,
        );
      }
      expect(
        request.url.toString(),
        '$appUpdateExpandedAssetsUrl/v1.0.2',
      );
      return http.Response(
        '<a href="/TimeRunis/tr-pixiv-app/releases/download/v1.0.2/'
        'TR-Pixiv-1.0.2+5-android-arm64-v8a.apk" rel="nofollow">'
        '<span class="text-bold">TR-Pixiv-1.0.2+5-android-arm64-v8a.apk</span></a>'
        '<clipboard-copy value="sha256:$digest"></clipboard-copy>',
        200,
      );
    });
    final result = await checkForAppUpdate(
      client: client,
      currentVersion: '1.0.1',
      target: AppUpdateTarget.android,
      androidAbi: 'arm64-v8a',
    );
    expect(result.hasUpdate, isTrue);
    expect(result.info?.fileName, contains('arm64-v8a'));
    expect(result.info?.sha256, digest);
    expect(result.info?.downloadUrl, contains('/releases/download/v1.0.2/'));
  });

  test('下载更新包会流式写入文件、报告进度并校验 SHA-256', () async {
    final directory = await Directory.systemTemp.createTemp('tr_update_test_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final bytes = List<int>.generate(8192, (index) => index % 251);
    final digest = sha256.convert(bytes).toString();
    final info = AppUpdateInfo(
      version: '1.0.1',
      downloadUrl: 'https://example.com/TR-Pixiv-1.0.1-windows-x64.zip',
      releaseUrl:
          'https://github.com/TimeRunis/tr-pixiv-app/releases/tag/v1.0.1',
      fileName: 'TR-Pixiv-1.0.1-windows-x64.zip',
      sha256: digest,
    );
    final progress = <int>[];
    final path = await downloadAppUpdate(
      info: info,
      client: MockClient((request) async {
        expect(request.url.host, 'example.com');
        return http.Response.bytes(
          bytes,
          200,
          headers: {'content-length': '${bytes.length}'},
        );
      }),
      directory: directory,
      onProgress: (received, total) {
        expect(total, bytes.length);
        progress.add(received);
      },
    );
    final file = File(path);
    expect(await file.exists(), isTrue);
    expect(await file.readAsBytes(), bytes);
    expect(progress.last, bytes.length);
    expect(file.path, endsWith('TR-Pixiv-1.0.1-windows-x64.zip'));

    await expectLater(
      downloadAppUpdate(
        info: AppUpdateInfo(
          version: '1.0.1',
          downloadUrl: info.downloadUrl,
          releaseUrl: info.releaseUrl,
          fileName: 'TR-Pixiv-invalid.zip',
          sha256: '0' * 64,
        ),
        client: MockClient((_) async => http.Response.bytes(bytes, 200)),
        directory: directory,
      ),
      throwsA(
        isA<AppUpdateException>().having(
          (error) => error.message,
          'message',
          contains('校验失败'),
        ),
      ),
    );
    expect(
      await File('${directory.path}/TR-Pixiv-invalid.zip').exists(),
      isFalse,
    );
  });

  test('自动解压更新包到目标目录、替换旧目录并拒绝目录穿越', () async {
    final directory = await Directory.systemTemp.createTemp('tr_extract_test_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final archive = Archive();
    archive.addFile(ArchiveFile.bytes('readme.txt', utf8.encode('hello')));
    archive.addFile(
      ArchiveFile.bytes('data/inner.txt', utf8.encode('inside-update')),
    );
    final zip = File(p.join(directory.path, 'update.zip'))
      ..writeAsBytesSync(ZipEncoder().encode(archive));
    final destination = Directory(p.join(directory.path, 'extracted'))
      ..createSync();
    File(p.join(destination.path, 'old.txt')).writeAsStringSync('old');

    final extracted = extractAppUpdateArchive(
      archivePath: zip.path,
      destinationPath: destination.path,
    );
    expect(extracted, destination.path);
    expect(
      File(p.join(destination.path, 'readme.txt')).readAsStringSync(),
      'hello',
    );
    expect(
      File(p.join(destination.path, 'data', 'inner.txt')).readAsStringSync(),
      'inside-update',
    );
    expect(File(p.join(destination.path, 'old.txt')).existsSync(), isFalse);

    final bad = Archive();
    bad.addFile(ArchiveFile.bytes('../escape.txt', utf8.encode('bad')));
    final badZip = File(p.join(directory.path, 'bad.zip'))
      ..writeAsBytesSync(ZipEncoder().encode(bad));
    final target = p.join(directory.path, 'safe-target');
    expect(
      () => extractAppUpdateArchive(
        archivePath: badZip.path,
        destinationPath: target,
      ),
      throwsA(isA<AppUpdateException>()),
    );
    expect(File(p.join(directory.path, 'escape.txt')).existsSync(), isFalse);
    expect(Directory(target).existsSync(), isFalse);
  });
}
