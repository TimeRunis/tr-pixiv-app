import 'dart:math' as math;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../core/credential_store.dart';
import '../data/pixiv_client.dart';

/// pixiv 当前的登录入口（不是旧的 login.php 路径）。
const pixivLoginUrl = 'https://accounts.pixiv.net/login';

/// 校验 PHPSESSID 是否有效，并写入系统安全存储。
Future<bool> showManualSessionDialog(BuildContext context) async {
  final result = await showTrPanel<bool>(
    context: context,
    builder: (_) =>
        const TrPanelDialog('使用 Session ID 登录', _ManualSessionForm()),
  );
  return result ?? false;
}

/// 打开内嵌浏览器登录页。登录成功后读取 pixiv.net 的 PHPSESSID 并验证。
Future<bool> showPixivLoginDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _PixivWebLoginDialog(),
  );
  return result ?? false;
}

class _ManualSessionForm extends StatefulWidget {
  const _ManualSessionForm();

  @override
  State<_ManualSessionForm> createState() => _ManualSessionFormState();
}

class _ManualSessionFormState extends State<_ManualSessionForm> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openBrowser() async {
    try {
      await launchUrl(
        Uri.parse(pixivLoginUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      if (mounted) setState(() => _error = '无法打开系统浏览器，请手动访问 pixiv.net 登录。');
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (normalizeSessionId(_controller.text) == null) {
      setState(() {
        _error =
            'Session ID 格式不正确，请粘贴完整的 PHPSESSID，或包含 PHPSESSID=… 的 Cookie 文本。';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.read(context).connectSession(_controller.text);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrText(
          '先登录 pixiv，再从浏览器开发者工具的 Application → Cookies → https://www.pixiv.net 中复制 PHPSESSID 的值。也可以直接粘贴包含 PHPSESSID=… 的整段 Cookie 文本。',
          style: ui.caption.copyWith(fontSize: 13, height: 1.6),
        ),
        const SizedBox(height: 12),
        TrInput(
          controller: _controller,
          hint: 'PHPSESSID=…',
          label: 'pixiv Session ID',
          icon: LucideIcons.lock,
          maxLines: 2,
          onSubmitted: (_) => _submit(),
          error: _error,
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _openBrowser,
            icon: const Icon(LucideIcons.externalLink, size: 15),
            label: const TrText('在系统浏览器中打开 pixiv 登录页'),
          ),
        ),
        const SizedBox(height: 4),
        TrText(
          '会话会先经过验证，再保存到系统安全存储；应用只会将它用于发往 pixiv.net 的浏览与搜索请求。',
          style: ui.caption.copyWith(height: 1.5),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const TrText('取消'),
                ),
              ),
            ),
            TrButton(
              '验证并登录',
              icon: LucideIcons.check,
              loading: _busy,
              onPressed: _submit,
            ),
          ],
        ),
      ],
    );
  }
}

class _PixivWebLoginDialog extends StatefulWidget {
  const _PixivWebLoginDialog();

  @override
  State<_PixivWebLoginDialog> createState() => _PixivWebLoginDialogState();
}

class _PixivWebLoginDialogState extends State<_PixivWebLoginDialog> {
  bool _checking = false;
  bool _finished = false;
  String? _message;

  Future<void> _collectCookie({required bool manual}) async {
    if (_checking || _finished) return;
    final app = AppScope.read(context);
    setState(() {
      _checking = true;
      _message = null;
    });
    try {
      final cookies = await CookieManager.instance().getCookies(
        url: WebUri('https://www.pixiv.net'),
      );
      String? session;
      for (final cookie in cookies) {
        if (cookie.name == 'PHPSESSID' &&
            cookie.value.isNotEmpty &&
            normalizeSessionId(cookie.value) != null) {
          session = cookie.value;
          break;
        }
      }
      if (session == null) {
        if (mounted) {
          setState(() {
            _message = manual
                ? '没有检测到有效的登录会话。请先在上方页面完成 pixiv 登录，再点击「完成登录」。'
                : null;
          });
        }
        return;
      }
      await app.connectSession(session);
      if (!mounted) return;
      _finished = true;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _message = errorMessage(error));
    } finally {
      if (mounted && !_finished) setState(() => _checking = false);
    }
  }

  Future<void> _manualLogin() async {
    final ok = await showManualSessionDialog(context);
    if (ok && mounted) {
      _finished = true;
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final height = math.min(760.0, MediaQuery.sizeOf(context).height - 48);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 980,
        height: math.max(360, height),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 10, 10),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: context.selectionTint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      LucideIcons.lock,
                      size: 17,
                      color: context.accent,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TrText(
                          '登录 pixiv',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: ui.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        TrText(
                          '在下面的 pixiv 官方页面完成登录，应用只读取会话 Cookie',
                          style: ui.caption,
                        ),
                      ],
                    ),
                  ),
                  TrToolButton(
                    LucideIcons.x,
                    '关闭登录窗口',
                    () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: InAppWebView(
                initialUrlRequest: URLRequest(url: WebUri(pixivLoginUrl)),
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  thirdPartyCookiesEnabled: true,
                  sharedCookiesEnabled: true,
                ),
                onLoadStop: (controller, url) {
                  _collectCookie(manual: false);
                },
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_message != null) ...[
                    TrNotice(_message!, tone: TrTone.danger),
                    const SizedBox(height: 10),
                  ],
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TrButton(
                        '完成登录',
                        icon: LucideIcons.check,
                        loading: _checking,
                        onPressed: () => _collectCookie(manual: true),
                      ),
                      TrButton(
                        '改用 Session ID',
                        style: TrButtonStyle.secondary,
                        icon: LucideIcons.lock,
                        onPressed: _checking ? null : _manualLogin,
                      ),
                      TrText('登录页由 pixiv 提供，应用不会读取你的密码。', style: ui.caption),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
