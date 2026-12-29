import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../app.dart';
import '../../../core/services/credential_store.dart';
import '../../../data/pixiv_client.dart';
import '../../sheets/login_sheet.dart';
import 'login_webview.dart';

class PixivWebLoginDialog extends StatefulWidget {
  const PixivWebLoginDialog({super.key});

  @override
  State<PixivWebLoginDialog> createState() => _PixivWebLoginDialogState();
}

class _PixivWebLoginDialogState extends State<PixivWebLoginDialog> {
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
      final cookies = await readPixivWebCookies();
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
    final adaptive = context.trAdaptive;
    final height = math.min(760.0, MediaQuery.sizeOf(context).height - 48);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: math.min(980.0, MediaQuery.sizeOf(context).width - 48),
        height: math.max(360, height),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                adaptive.space(20),
                adaptive.space(12),
                adaptive.space(10),
                adaptive.space(10),
              ),
              child: Row(
                children: [
                  Container(
                    width: adaptive.componentSize(34),
                    height: adaptive.componentSize(34),
                    decoration: BoxDecoration(
                      color: context.selectionTint,
                      borderRadius: BorderRadius.circular(
                        adaptive.componentSize(10),
                      ),
                    ),
                    child: TrIcon(
                      LucideIcons.lock,
                      size: 17,
                      color: context.accent,
                    ),
                  ),
                  SizedBox(width: adaptive.space(11)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TrText(
                          '登录 pixiv',
                          variant: TrTextVariant.title,
                          style: TextStyle(color: ui.ink),
                        ),
                        SizedBox(height: adaptive.space(2)),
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
              child: PixivLoginWebView(
                onLoadStop: () => _collectCookie(manual: false),
              ),
            ),
            const Divider(),
            TrColumn(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (_message != null) TrNotice(_message!, tone: TrTone.danger),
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
          ],
        ),
      ),
    );
  }
}
