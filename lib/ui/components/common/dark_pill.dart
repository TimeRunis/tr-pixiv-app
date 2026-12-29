import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

/// 深色半透明胶囊背景色。
const darkPillColor = Color(0xd916191e);

class DarkPill extends StatelessWidget {
  const DarkPill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: darkPillColor,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.trAdaptive.space(4),
        vertical: context.trAdaptive.space(3),
      ),
      child: child,
    ),
  );
}
