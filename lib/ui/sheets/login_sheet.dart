import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../components/business/manual_session_form.dart';
import '../components/business/pixiv_web_login_dialog.dart';

export '../components/business/login_webview.dart' show pixivLoginUrl;

/// 校验 PHPSESSID 是否有效，并写入系统安全存储。
Future<bool> showManualSessionDialog(BuildContext context) async {
  final result = await showTrPanel<bool>(
    context: context,
    builder: (_) =>
        const TrPanelDialog('使用 Session ID 登录', ManualSessionForm()),
  );
  return result ?? false;
}

/// 打开内嵌浏览器登录页。登录成功后读取 pixiv.net 的 PHPSESSID 并验证。
Future<bool> showPixivLoginDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PixivWebLoginDialog(),
  );
  return result ?? false;
}
