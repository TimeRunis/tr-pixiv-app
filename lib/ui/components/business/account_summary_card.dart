import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/controllers/app_controller.dart';

class AccountSummaryCard extends StatelessWidget {
  const AccountSummaryCard({
    super.key,
    required this.controller,
    required this.onTap,
  });

  final AppController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final signedIn = controller.signedIn;
    final subtitle = signedIn
        ? (controller.allowR18 ? '已登录 · R-18 搜索已开启' : '已登录 · 可以使用完整搜索')
        : '未登录 · 点击登录 pixiv';
    return TrRow(
      minHeight: 0,
      padding: const EdgeInsets.all(11),
      spacing: 9,
      borderRadius: BorderRadius.circular(16),
      selected: signedIn,
      backgroundColor: signedIn ? context.selectionTint : ui.canvas,
      borderColor: signedIn ? context.accent : ui.line,
      onTap: onTap,
      leading: Container(
        width: adaptive.componentSize(34),
        height: adaptive.componentSize(34),
        decoration: BoxDecoration(
          color: signedIn ? context.accent.withValues(alpha: 0.14) : ui.soft,
          shape: BoxShape.circle,
        ),
        child: TrIcon(
          signedIn ? LucideIcons.circleCheck : LucideIcons.logIn,
          size: 17,
          color: signedIn ? context.accent : ui.muted,
        ),
      ),
      title: TrText(
        signedIn ? 'pixiv 已连接' : '连接 pixiv 账号',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: ui.ink,
        ),
      ),
      subtitle: TrText(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: ui.caption.copyWith(fontSize: 11.5),
      ),
      trailing: TrIcon(LucideIcons.chevronRight, size: 15, color: ui.muted),
    );
  }
}
