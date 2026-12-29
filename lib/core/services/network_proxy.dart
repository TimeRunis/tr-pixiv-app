import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:socks5_proxy/socks_client.dart';

enum ProxyProtocol {
  http('HTTP', 'http'),
  socks5('SOCKS5', 'socks5');

  const ProxyProtocol(this.label, this.scheme);
  final String label;
  final String scheme;
}

/// 一个规范化后的代理端点。设置页会把它拆成协议、IP / 主机、端口三项输入。
class ProxyEndpoint {
  const ProxyEndpoint({
    required this.protocol,
    required this.host,
    required this.port,
  });

  final ProxyProtocol protocol;
  final String host;
  final int port;

  String get url =>
      Uri(scheme: protocol.scheme, host: host, port: port).toString();

  /// 解析文本地址；空内容返回 null，格式不支持或无效时抛出 [FormatException]。
  ///
  /// 没写协议时按 HTTP 处理，保持对 `127.0.0.1:7897` 这种输入的兼容。
  static ProxyEndpoint? tryParse(String? raw) {
    final text = raw?.trim() ?? '';
    if (text.isEmpty) return null;
    var candidate = text;
    if (!candidate.contains('://')) candidate = 'http://$candidate';
    final uri = Uri.tryParse(candidate);
    if (uri == null || uri.host.isEmpty) {
      throw const FormatException('代理地址格式不正确，请填写 IP（或主机）与端口。');
    }
    final scheme = uri.scheme.toLowerCase();
    final protocol = switch (scheme) {
      'http' => ProxyProtocol.http,
      'socks5' || 'socks5h' => ProxyProtocol.socks5,
      _ => throw const FormatException('目前仅支持 HTTP 与 SOCKS5 代理协议。'),
    };
    if (uri.userInfo.isNotEmpty) {
      throw const FormatException('暂不支持带用户名和密码的代理，请先在代理软件中放行本机访问。');
    }
    final port = uri.hasPort
        ? uri.port
        : (protocol == ProxyProtocol.socks5 ? 1080 : 80);
    if (port < 1 || port > 65535) {
      throw const FormatException('代理端口必须在 1 到 65535 之间。');
    }
    if (protocol == ProxyProtocol.socks5 &&
        InternetAddress.tryParse(uri.host) == null &&
        uri.host.toLowerCase() != 'localhost') {
      throw const FormatException('SOCKS5 代理的 IP 栏请填写 IP 地址，例如 127.0.0.1。');
    }
    return ProxyEndpoint(protocol: protocol, host: uri.host, port: port);
  }
}

/// 规范化代理地址；空字符串表示直连，无法解析时抛出 [FormatException]。
String? normalizeProxyUrl(String? raw) => ProxyEndpoint.tryParse(raw)?.url;

/// 从协议、IP / 主机与端口组合出规范化代理地址。
String? normalizeProxyParts(ProxyProtocol protocol, String host, String port) {
  final cleanHost = host.trim().replaceAll('[', '').replaceAll(']', '');
  final cleanPort = port.trim();
  if (cleanHost.isEmpty) {
    throw const FormatException('请填写代理 IP（或主机）。');
  }
  final parsedPort = int.tryParse(cleanPort);
  if (parsedPort == null || parsedPort < 1 || parsedPort > 65535) {
    throw const FormatException('代理端口必须是 1 到 65535 之间的整数。');
  }
  return normalizeProxyUrl(
    Uri(scheme: protocol.scheme, host: cleanHost, port: parsedPort).toString(),
  );
}

/// 从常见代理环境变量中读取一个可用的代理，忽略格式不支持的值。
String? environmentProxyUrl() {
  final env = Platform.environment;
  for (final key in const [
    'HTTPS_PROXY',
    'https_proxy',
    'HTTP_PROXY',
    'http_proxy',
    'ALL_PROXY',
    'all_proxy',
  ]) {
    final value = env[key];
    if (value == null || value.trim().isEmpty) continue;
    try {
      final normalized = normalizeProxyUrl(value);
      if (normalized != null) return normalized;
    } on FormatException {
      // 环境变量可能是其他协议，继续尝试后面的变量。
    }
  }
  return null;
}

String _proxyHostPort(ProxyEndpoint endpoint) {
  final host = endpoint.host.contains(':')
      ? '[${endpoint.host}]'
      : endpoint.host;
  return '$host:${endpoint.port}';
}

String Function(Uri) proxyFinderFor(String? proxyUrl) {
  final endpoint = ProxyEndpoint.tryParse(proxyUrl);
  if (endpoint == null) return HttpClient.findProxyFromEnvironment;
  final hostPort = _proxyHostPort(endpoint);
  if (endpoint.protocol == ProxyProtocol.socks5) return (_) => 'DIRECT';
  return (_) => 'PROXY $hostPort';
}

/// 把代理应用到任意 [HttpClient]（HTTP 走 findProxy，SOCKS5 走 connectionFactory）。
void applyProxyToHttpClient(HttpClient client, {String? proxyUrl}) {
  final endpoint = ProxyEndpoint.tryParse(proxyUrl);
  if (endpoint == null) {
    client.findProxy = HttpClient.findProxyFromEnvironment;
    return;
  }
  if (endpoint.protocol == ProxyProtocol.http) {
    final hostPort = _proxyHostPort(endpoint);
    client.findProxy = (_) => 'PROXY $hostPort';
    return;
  }
  final address =
      InternetAddress.tryParse(endpoint.host) ??
      (endpoint.host.toLowerCase() == 'localhost'
          ? InternetAddress.loopbackIPv4
          : null);
  if (address == null) {
    throw const FormatException('SOCKS5 代理的 IP 栏请填写 IP 地址，例如 127.0.0.1。');
  }
  SocksTCPClient.assignToHttpClientWithSecureOptions(client, [
    ProxySettings(address, endpoint.port),
  ]);
  client.findProxy = (_) => 'DIRECT';
}

/// 应用内 API 与图片缓存请求使用的客户端。
http.Client createProxiedHttpClient({String? proxyUrl}) {
  final client = HttpClient();
  applyProxyToHttpClient(client, proxyUrl: proxyUrl);
  return IOClient(client);
}

class _ProxyHttpOverrides extends HttpOverrides {
  _ProxyHttpOverrides(this.proxyUrl);

  final String? proxyUrl;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    applyProxyToHttpClient(client, proxyUrl: proxyUrl);
    return client;
  }
}

/// 让 Flutter / WebView 之外仍直接创建 HttpClients 的组件也使用同一代理。
void applyGlobalProxy(String? proxyUrl) {
  HttpOverrides.global = _ProxyHttpOverrides(proxyUrl);
}

class ProxyTestResult {
  const ProxyTestResult({
    required this.ok,
    required this.message,
    this.latencyMs,
    this.statusCode,
  });

  final bool ok;
  final String message;
  final int? latencyMs;
  final int? statusCode;
}

const _proxyTestUrl =
    'https://www.pixiv.net/ranking.php?format=json&mode=daily&content=illust&p=1&lang=zh';
const _proxyTestUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

/// 使用填写的代理实际请求一次 pixiv 排行榜接口，报告连通性与耗时。
///
/// 测试不会修改当前已保存的代理；测试客户端会单独创建并在结束后关闭。
Future<ProxyTestResult> testProxyConnection(
  String? rawProxyUrl, {
  Duration timeout = const Duration(seconds: 12),
  http.Client Function(String normalizedProxyUrl)? clientFactory,
}) async {
  ProxyEndpoint? endpoint;
  try {
    endpoint = ProxyEndpoint.tryParse(rawProxyUrl);
  } on FormatException catch (error) {
    return ProxyTestResult(ok: false, message: error.message);
  }
  if (endpoint == null) {
    return const ProxyTestResult(ok: false, message: '请先填写协议、IP 与端口。');
  }
  final watch = Stopwatch()..start();
  http.Client? client;
  try {
    client = clientFactory != null
        ? clientFactory(endpoint.url)
        : createProxiedHttpClient(proxyUrl: endpoint.url);
    final request = http.Request('GET', Uri.parse(_proxyTestUrl))
      ..headers.addAll(const {
        'User-Agent': _proxyTestUserAgent,
        'Accept': 'application/json, text/plain, */*',
        'Referer': 'https://www.pixiv.net/',
      });
    final response = await client.send(request).timeout(timeout);
    await response.stream.drain<void>().timeout(timeout);
    watch.stop();
    final latency = watch.elapsedMilliseconds;
    if (response.statusCode >= 200 && response.statusCode < 400) {
      return ProxyTestResult(
        ok: true,
        latencyMs: latency,
        statusCode: response.statusCode,
        message: '连接成功 · $latency ms · pixiv 响应正常',
      );
    }
    if (response.statusCode == 407) {
      return ProxyTestResult(
        ok: false,
        latencyMs: latency,
        statusCode: response.statusCode,
        message: '代理需要身份认证（HTTP 407），当前版本暂不支持带密码的代理。',
      );
    }
    return ProxyTestResult(
      ok: false,
      latencyMs: latency,
      statusCode: response.statusCode,
      message: '代理已连上，但 pixiv 返回 HTTP ${response.statusCode}，请检查代理出口。',
    );
  } on TimeoutException {
    return ProxyTestResult(
      ok: false,
      message: '连接超时（${timeout.inSeconds} 秒），请检查 IP、端口、协议与网络。',
    );
  } on HandshakeException catch (error) {
    return ProxyTestResult(ok: false, message: '握手失败：${error.message}');
  } on SocketException catch (error) {
    final detail = error.osError?.message ?? error.message;
    return ProxyTestResult(ok: false, message: '无法连接代理：$detail');
  } on http.ClientException catch (error) {
    return ProxyTestResult(ok: false, message: '代理连接失败：${error.message}');
  } on FormatException catch (error) {
    return ProxyTestResult(ok: false, message: error.message);
  } catch (error) {
    return ProxyTestResult(ok: false, message: '代理连接失败：$error');
  } finally {
    client?.close();
  }
}
