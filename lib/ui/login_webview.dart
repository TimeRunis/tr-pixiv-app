import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview_windows/flutter_inappwebview_windows.dart'
    as windows_webview;
import 'package:flutter_inappwebview_platform_interface/flutter_inappwebview_platform_interface.dart'
    as inappwebview;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

const pixivLoginUrl = 'https://accounts.pixiv.net/login';

class PixivWebCookie {
  const PixivWebCookie(this.name, this.value);

  final String name;
  final String value;
}

Future<List<PixivWebCookie>> readPixivWebCookies() async {
  if (defaultTargetPlatform == TargetPlatform.windows) {
    final cookies = await windows_webview.WindowsCookieManager.instance()
        .getCookies(url: inappwebview.WebUri('https://www.pixiv.net'));
    return cookies
        .map((cookie) => PixivWebCookie(cookie.name, cookie.value))
        .toList(growable: false);
  }

  final cookies = await WebViewCookieManager().getCookies(
    domain: Uri.parse('https://www.pixiv.net'),
  );
  return cookies
      .map((cookie) => PixivWebCookie(cookie.name, cookie.value))
      .toList(growable: false);
}

Future<void> clearPixivWebCookies() async {
  if (defaultTargetPlatform == TargetPlatform.windows) {
    await windows_webview.WindowsCookieManager.instance().deleteAllCookies();
  } else {
    await WebViewCookieManager().clearCookies();
  }
}

class PixivLoginWebView extends StatelessWidget {
  const PixivLoginWebView({super.key, required this.onLoadStop});

  final VoidCallback onLoadStop;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      return _WindowsPixivLoginWebView(onLoadStop: onLoadStop);
    }
    return _MobilePixivLoginWebView(onLoadStop: onLoadStop);
  }
}

class _WindowsPixivLoginWebView extends StatelessWidget {
  const _WindowsPixivLoginWebView({required this.onLoadStop});

  final VoidCallback onLoadStop;

  @override
  Widget build(BuildContext context) => _WindowsPlatformWidget(
    params: windows_webview.WindowsInAppWebViewWidgetCreationParams(
      initialUrlRequest: inappwebview.URLRequest(
        url: inappwebview.WebUri(pixivLoginUrl),
      ),
      initialSettings: inappwebview.InAppWebViewSettings(
        javaScriptEnabled: true,
        thirdPartyCookiesEnabled: true,
        sharedCookiesEnabled: true,
      ),
      onLoadStop: (controller, url) => onLoadStop(),
    ),
  );
}

class _WindowsPlatformWidget extends StatefulWidget {
  const _WindowsPlatformWidget({required this.params});

  final windows_webview.WindowsInAppWebViewWidgetCreationParams params;

  @override
  State<_WindowsPlatformWidget> createState() => _WindowsPlatformWidgetState();
}

class _WindowsPlatformWidgetState extends State<_WindowsPlatformWidget> {
  late final windows_webview.WindowsInAppWebViewWidget _platformWidget =
      windows_webview.WindowsInAppWebViewWidget(widget.params);

  @override
  Widget build(BuildContext context) => _platformWidget.build(context);

  @override
  void dispose() {
    _platformWidget.dispose();
    super.dispose();
  }
}

class _MobilePixivLoginWebView extends StatefulWidget {
  const _MobilePixivLoginWebView({required this.onLoadStop});

  final VoidCallback onLoadStop;

  @override
  State<_MobilePixivLoginWebView> createState() =>
      _MobilePixivLoginWebViewState();
}

class _MobilePixivLoginWebViewState extends State<_MobilePixivLoginWebView> {
  late final WebViewController _controller;
  bool _configuredThirdPartyCookies = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: _configureThirdPartyCookies,
          onPageFinished: (_) => widget.onLoadStop(),
        ),
      )
      ..loadRequest(Uri.parse(pixivLoginUrl));
  }

  Future<void> _configureThirdPartyCookies(String url) async {
    if (_configuredThirdPartyCookies ||
        defaultTargetPlatform != TargetPlatform.android ||
        _controller.platform is! AndroidWebViewController) {
      return;
    }
    _configuredThirdPartyCookies = true;
    try {
      final cookieManager = WebViewCookieManager().platform;
      if (cookieManager is AndroidWebViewCookieManager) {
        await cookieManager.setAcceptThirdPartyCookies(
          _controller.platform as AndroidWebViewController,
          true,
        );
      }
    } catch (_) {
      // Login continues with the platform's default cookie settings.
    }
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);
}
