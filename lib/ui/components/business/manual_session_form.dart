import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app.dart';
import '../../../core/services/credential_store.dart';
import '../../../data/pixiv_client.dart';
import 'login_webview.dart';

class ManualSessionForm extends StatefulWidget {
  const ManualSessionForm({super.key});

  @override
  State<ManualSessionForm> createState() => _ManualSessionFormState();
}

class _ManualSessionFormState extends State<ManualSessionForm> {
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
    final adaptive = context.trAdaptive;
    return TrColumn(
      padding: EdgeInsets.zero,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        TrText(
          '先登录 pixiv，再从浏览器开发者工具的 Application → Cookies → https://www.pixiv.net 中复制 PHPSESSID 的值。也可以直接粘贴包含 PHPSESSID=… 的整段 Cookie 文本。',
          style: ui.caption.copyWith(fontSize: 13, height: 1.6),
        ),
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(8)),
          child: TrInput(
            controller: _controller,
            hint: 'PHPSESSID=…',
            label: 'pixiv Session ID',
            icon: LucideIcons.lock,
            maxLines: 2,
            onSubmitted: (_) => _submit(),
            error: _error,
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(2)),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _openBrowser,
              icon: const TrIcon(LucideIcons.externalLink, size: 15),
              label: const TrText('在系统浏览器中打开 pixiv 登录页'),
            ),
          ),
        ),
        TrText(
          '会话会先经过验证，再保存到系统安全存储；应用只会将它用于发往 pixiv.net 的浏览与搜索请求。',
          style: ui.caption.copyWith(height: 1.5),
        ),
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(12)),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const TrText('取消', autoContrast: false),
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
        ),
      ],
    );
  }
}
