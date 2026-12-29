import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../common/dark_pill.dart';

/// 画面底部控件条：左侧自定义按钮、居中分页/播放控件、右侧全屏切换。
class ViewerControls extends StatelessWidget {
  const ViewerControls({
    super.key,
    this.leading,
    this.center,
    required this.fullScreen,
    required this.onToggleFullScreen,
  });

  final Widget? leading;
  final Widget? center;
  final bool fullScreen;
  final VoidCallback onToggleFullScreen;

  @override
  Widget build(BuildContext context) {
    final adaptive = context.trAdaptive;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0x94000000)],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              adaptive.space(14),
              adaptive.space(42),
              adaptive.space(14),
              adaptive.space(14),
            ),
            child: Row(
              spacing: 8,
              children: [
                ?leading,
                Expanded(
                  child: Center(
                    child: FittedBox(fit: BoxFit.scaleDown, child: center),
                  ),
                ),
                Material(
                  color: darkPillColor,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: TrToolButton(
                    key: const ValueKey('artwork-fullscreen-toggle'),
                    fullScreen ? LucideIcons.minimize : LucideIcons.maximize,
                    fullScreen ? '退出全屏' : '全屏预览',
                    onToggleFullScreen,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
