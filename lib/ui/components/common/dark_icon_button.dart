import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class DarkIconButton extends StatelessWidget {
  const DarkIconButton({
    super.key,
    this.icon,
    required this.tooltip,
    this.onTap,
    this.trailingLabel,
  });

  final IconData? icon;
  final String? trailingLabel;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final adaptive = context.trAdaptive;
    final foreground = enabled
        ? Colors.white
        : Colors.white.withValues(alpha: 0.34);
    return TrTooltip(
      tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: adaptive.space(trailingLabel == null ? 8 : 10),
              vertical: adaptive.space(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) TrIcon(icon, size: 18, color: foreground),
                if (icon != null && trailingLabel != null)
                  SizedBox(width: adaptive.space(5)),
                if (trailingLabel != null)
                  TrText(
                    trailingLabel!,
                    style: TextStyle(
                      color: enabled ? null : foreground,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
