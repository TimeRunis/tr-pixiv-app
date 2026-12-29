import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class FollowingLoginPrompt extends StatelessWidget {
  const FollowingLoginPrompt({super.key, required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          adaptive.space(24),
          adaptive.space(24),
          adaptive.space(24),
          adaptive.space(24) + MediaQuery.paddingOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: adaptive.componentSize(68),
                height: adaptive.componentSize(68),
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
              SizedBox(height: adaptive.space(18)),
              TrText(
                '登录后查看已关注画师的新作',
                textAlign: TextAlign.center,
                style: ui.heading.copyWith(fontSize: 24),
              ),
              SizedBox(height: adaptive.space(9)),
              TrText(
                '连接 pixiv 账号后，这里会按更新时间整理你关注的画师最新发布的作品。全年龄浏览与搜索不需要登录。',
                textAlign: TextAlign.center,
                style: ui.caption.copyWith(fontSize: 13.5, height: 1.6),
              ),
              SizedBox(height: adaptive.space(20)),
              TrButton(
                '去设置登录',
                icon: LucideIcons.logIn,
                onPressed: onOpenSettings,
              ),
              SizedBox(height: adaptive.space(10)),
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
