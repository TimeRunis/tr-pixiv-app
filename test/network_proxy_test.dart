import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tr_pixiv/core/controllers/app_controller.dart';
import 'package:tr_pixiv/core/services/credential_store.dart';
import 'package:tr_pixiv/core/services/network_proxy.dart';

import 'support/fake_pixiv_api.dart';

void main() {
  group('代理地址规范化', () {
    test('接受 HTTP 与 SOCKS5 并规范化', () {
      expect(normalizeProxyUrl('127.0.0.1:7897'), 'http://127.0.0.1:7897');
      expect(
        normalizeProxyUrl(' http://localhost:8080/ '),
        'http://localhost:8080',
      );
      expect(
        normalizeProxyUrl('socks5://127.0.0.1:7890'),
        'socks5://127.0.0.1:7890',
      );
      expect(
        normalizeProxyUrl('socks5h://127.0.0.1:7890'),
        'socks5://127.0.0.1:7890',
      );
      expect(normalizeProxyUrl(''), isNull);
      expect(normalizeProxyUrl('   '), isNull);
      expect(normalizeProxyUrl(null), isNull);
    });

    test('拒绝不支持的协议、认证代理、错误端口与 SOCKS 域名', () {
      expect(
        () => normalizeProxyUrl('https://127.0.0.1:7897'),
        throwsFormatException,
      );
      expect(
        () => normalizeProxyUrl('socks4://127.0.0.1:7897'),
        throwsFormatException,
      );
      expect(
        () => normalizeProxyUrl('http://user:pass@127.0.0.1:7897'),
        throwsFormatException,
      );
      expect(
        () => normalizeProxyUrl('http://127.0.0.1:99999'),
        throwsFormatException,
      );
      expect(() => normalizeProxyUrl('http://'), throwsFormatException);
      expect(
        () => normalizeProxyUrl('socks5://proxy.local:7890'),
        throwsFormatException,
      );
    });

    test('按协议、IP 与端口三段组合', () {
      expect(
        normalizeProxyParts(ProxyProtocol.http, ' 127.0.0.1 ', '7897'),
        'http://127.0.0.1:7897',
      );
      expect(
        normalizeProxyParts(ProxyProtocol.socks5, '127.0.0.1', '7890'),
        'socks5://127.0.0.1:7890',
      );
      expect(
        normalizeProxyParts(ProxyProtocol.socks5, '[::1]', '1080'),
        'socks5://[::1]:1080',
      );
      expect(
        () => normalizeProxyParts(ProxyProtocol.http, '', '7890'),
        throwsFormatException,
      );
      expect(
        () => normalizeProxyParts(ProxyProtocol.http, '127.0.0.1', 'abc'),
        throwsFormatException,
      );
      expect(
        () => normalizeProxyParts(ProxyProtocol.http, '127.0.0.1', '70000'),
        throwsFormatException,
      );
    });
  });

  group('测试连接按钮使用的连通性探测', () {
    test('成功时返回 pixiv 响应与耗时，并传入规范化地址', () async {
      String? normalizedGivenToFactory;
      late Uri requested;
      final result = await testProxyConnection(
        'socks5://127.0.0.1:7890',
        clientFactory: (proxyUrl) {
          normalizedGivenToFactory = proxyUrl;
          return MockClient((request) async {
            requested = request.url;
            return http.Response('{"contents":[]}', 200);
          });
        },
      );
      expect(normalizedGivenToFactory, 'socks5://127.0.0.1:7890');
      expect(requested.host, 'www.pixiv.net');
      expect(requested.path, '/ranking.php');
      expect(requested.queryParameters['format'], 'json');
      expect(result.ok, isTrue);
      expect(result.statusCode, 200);
      expect(result.latencyMs, isNotNull);
      expect(result.message, contains('连接成功'));
    });

    test('407 提示需要认证，服务错误提示端口出口', () async {
      final auth = await testProxyConnection(
        'http://127.0.0.1:7897',
        clientFactory: (_) => MockClient((_) async => http.Response('', 407)),
      );
      expect(auth.ok, isFalse);
      expect(auth.statusCode, 407);
      expect(auth.message, contains('认证'));

      final error = await testProxyConnection(
        'http://127.0.0.1:7897',
        clientFactory: (_) => MockClient((_) async => http.Response('', 502)),
      );
      expect(error.ok, isFalse);
      expect(error.message, contains('HTTP 502'));
    });

    test('连接失败、空输入与超时给出可操作提示', () async {
      final refused = await testProxyConnection(
        'http://127.0.0.1:7897',
        clientFactory: (_) => MockClient((_) async {
          throw const SocketException('connection refused');
        }),
      );
      expect(refused.ok, isFalse);
      expect(refused.message, contains('无法连接代理'));

      final empty = await testProxyConnection('');
      expect(empty.ok, isFalse);
      expect(empty.message, contains('请先填写'));

      final pending = Completer<http.Response>();
      addTearDown(() {
        if (!pending.isCompleted) pending.complete(http.Response('', 500));
      });
      final timeout = await testProxyConnection(
        'http://127.0.0.1:7897',
        timeout: const Duration(milliseconds: 20),
        clientFactory: (_) => MockClient((_) => pending.future),
      );
      expect(timeout.ok, isFalse);
      expect(timeout.message, contains('超时'));
    });
  });

  test('AppController 会应用、持久化并允许测试 HTTP / SOCKS5 代理', () async {
    SharedPreferences.setMockInitialValues({AppController.proxyKey: ''});
    final prefs = await SharedPreferences.getInstance();
    final api = FakePixivApi();
    final applied = <String?>[];
    final tested = <String?>[];
    final controller = AppController(
      api: api,
      credentials: MemoryCredentialStore(),
      prefs: prefs,
      onProxyChanged: applied.add,
      proxyTester: (url) async {
        tested.add(url);
        return const ProxyTestResult(ok: true, message: '连接成功', latencyMs: 18);
      },
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    expect(controller.proxyUrl, isNull);
    expect(api.proxyUrl, isNull);
    expect(applied, [null]);

    await controller.setProxyUrl('127.0.0.1:7897');
    expect(controller.proxyUrl, 'http://127.0.0.1:7897');
    expect(api.proxyUrl, 'http://127.0.0.1:7897');
    expect(prefs.getString(AppController.proxyKey), 'http://127.0.0.1:7897');
    expect(applied.last, 'http://127.0.0.1:7897');

    await controller.setProxyUrl('socks5://127.0.0.1:7890');
    expect(controller.proxyUrl, 'socks5://127.0.0.1:7890');
    expect(api.proxyUrl, 'socks5://127.0.0.1:7890');
    expect(applied.last, 'socks5://127.0.0.1:7890');

    await expectLater(
      controller.setProxyUrl('https://127.0.0.1:7890'),
      throwsFormatException,
    );
    expect(api.proxyUrl, 'socks5://127.0.0.1:7890');

    final result = await controller.testProxy('socks5://127.0.0.1:7890');
    expect(result.ok, isTrue);
    expect(tested, ['socks5://127.0.0.1:7890']);

    await controller.setProxyUrl('');
    expect(controller.proxyUrl, isNull);
    expect(api.proxyUrl, isNull);
    expect(prefs.getString(AppController.proxyKey), '');
  });
}
