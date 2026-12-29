import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/controllers/app_controller.dart';

class AccountCard extends StatelessWidget {
  const AccountCard({
    super.key,
    required this.controller,
    required this.onLogin,
    required this.onManualLogin,
    required this.onSignOut,
  });

  final AppController controller;
  final VoidCallback onLogin;
  final VoidCallback onManualLogin;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final signedIn = controller.signedIn;
    return TrCard(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TrMenuRow(
            signedIn ? 'pixiv 已连接' : '尚未登录 pixiv',
            leading: TrIcon(
              signedIn ? LucideIcons.circleCheck : LucideIcons.userRound,
              size: 20,
              color: signedIn ? context.accent : ui.muted,
            ),
            subtitle: TrText(
              signedIn ? '会话已在系统安全存储中验证并保存' : '全年龄浏览与搜索无需登录；完整选项需要账号',
              style: ui.caption.copyWith(height: 1.45),
            ),
            trailing: signedIn
                ? TrButton(
                    '退出登录',
                    style: TrButtonStyle.secondary,
                    icon: LucideIcons.logOut,
                    onPressed: onSignOut,
                  )
                : null,
          ),
          if (!signedIn)
            Column(
              children: [
                const TrDivider(),
                TrMenuRow(
                  '登录 pixiv',
                  leading: const TrIcon(LucideIcons.logIn, size: 18),
                  trailing: TrButton(
                    '登录',
                    icon: LucideIcons.logIn,
                    onPressed: onLogin,
                  ),
                ),
                const TrDivider(),
                TrMenuRow(
                  '手动填写 Session ID',
                  leading: const TrIcon(LucideIcons.lock, size: 18),
                  trailing: TrButton(
                    '填写',
                    style: TrButtonStyle.secondary,
                    icon: LucideIcons.edit3,
                    onPressed: onManualLogin,
                  ),
                ),
              ],
            ),
          SizedBox(height: adaptive.space(6)),
          const TrDivider(),
          TrMenuRow(
            '允许搜索 R-18 内容',
            leading: const TrIcon(LucideIcons.shieldAlert, size: 18),
            subtitle: TrText(
              signedIn
                  ? '默认关闭。开启后，仍需要在搜索筛选里选择「R-18」才会只显示成人内容；关注页的范围请到关注页单独切换。'
                  : '需要先登录 pixiv 才能开启，默认关闭。',
              style: ui.caption,
            ),
            trailing: Switch(
              value: controller.allowR18,
              onChanged: signedIn ? controller.setAllowR18 : null,
              activeTrackColor: context.accent,
              activeThumbColor: readableOn(context.accent),
            ),
          ),
          SizedBox(height: adaptive.space(2)),
        ],
      ),
    );
  }
}
