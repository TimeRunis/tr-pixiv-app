import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

/// 分段控件的分段内边距：单段可用宽度越大，内边距越大，让拉宽的轨道
/// 保持与宽度相称的高度；窄分段回落到框架默认的紧凑内边距。
///
/// 供 [TrTabs.tabPaddingBuilder] 使用，可用宽度为 Expanded 后的单段宽度。
EdgeInsets adaptiveTabPadding(
  BuildContext context,
  int index,
  String label,
  bool selected,
  double availableWidth,
) {
  final adaptive = context.trAdaptive;
  final extra = ((availableWidth - 140) / 14).clamp(0.0, 6.0);
  return EdgeInsets.all(adaptive.space(2) + extra);
}
