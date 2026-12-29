import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Container(
            width: adaptive.componentSize(34),
            height: adaptive.componentSize(34),
            decoration: BoxDecoration(
              color: context.selectionTint,
              borderRadius: BorderRadius.circular(adaptive.componentSize(10)),
            ),
            child: TrIcon(icon, size: 17, color: context.accent),
          ),
          SizedBox(width: adaptive.space(12)),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TrText(
                title,
                variant: TrTextVariant.h5,
                style: TextStyle(color: ui.ink, letterSpacing: -0.2),
              ),
              if (subtitle != null) ...[
                SizedBox(height: adaptive.space(3)),
                TrText(subtitle!, style: ui.caption),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          SizedBox(width: adaptive.space(12)),
          trailing!,
        ],
      ],
    );
  }
}
