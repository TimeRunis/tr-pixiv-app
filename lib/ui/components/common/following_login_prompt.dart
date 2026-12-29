import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class FollowingLoginPrompt extends StatelessWidget {
  const FollowingLoginPrompt({super.key, required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: context.selectionTint,
                  shape: BoxShape.circle,
                ),
                child: TrIcon(
                  LucideIcons.users,
                  size: 30,
                  color: context.accent,
                ),
              ),
              const SizedBox(height: 18),
              TrText(
                '登录后查看已关注画师的新作',
                textAlign: TextAlign.center,
                style: ui.heading.copyWith(fontSize: 24),
              ),
              const SizedBox(height: 9),
              TrText(
                '连接 pixiv 账号后，这里会按更新时间整理你关注的画师最新发布的作品。全年龄浏览与搜索不需要登录。',
                textAlign: TextAlign.center,
                style: ui.caption.copyWith(fontSize: 13.5, height: 1.6),
              ),
              const SizedBox(height: 20),
              TrButton(
                '去设置登录',
                icon: LucideIcons.logIn,
                onPressed: onOpenSettings,
              ),
              const SizedBox(height: 10),
              TrText(
                '登录后可查看关注新作，也可以在作者主页主动关注或取消关注画师。',
                textAlign: TextAlign.center,
                style: ui.caption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
