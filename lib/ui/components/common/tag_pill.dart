import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class TagPill extends StatelessWidget {
  const TagPill({
    super.key,
    required this.label,
    this.icon,
    this.tooltip,
    this.onTap,
    this.onRemove,
    this.selected = false,
    this.dense = false,
    this.trailingLabel,
    this.enabled = true,
  });

  final String label;
  final IconData? icon;
  final String? tooltip;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final bool selected;
  final bool dense;
  final String? trailingLabel;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final interactive = enabled && (onTap != null || onRemove != null);
    final shape = StadiumBorder(
      side: BorderSide(
        color: selected ? context.accent.withValues(alpha: 0.55) : ui.line,
      ),
    );
    Widget content = Material(
      color: !enabled
          ? ui.soft.withValues(alpha: 0.45)
          : (selected ? context.selectionTint : ui.soft),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: shape,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: adaptive.space(dense ? 10 : 12),
            vertical: adaptive.space(dense ? 6 : 8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                TrIcon(
                  icon,
                  size: dense ? 13 : 14,
                  color: !enabled
                      ? ui.muted.withValues(alpha: 0.45)
                      : (selected ? context.accent : ui.muted),
                ),
                SizedBox(width: adaptive.space(6)),
              ],
              Flexible(
                child: TrText(
                  label,
                  overflow: TextOverflow.ellipsis,
                  color: enabled ? null : ui.muted,
                  style: TextStyle(
                    fontSize: dense ? 12.5 : 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (trailingLabel != null) ...[
                SizedBox(width: adaptive.space(6)),
                TrText(
                  trailingLabel!,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: dense ? 11.5 : 12,
                    color: enabled
                        ? ui.muted
                        : ui.muted.withValues(alpha: 0.55),
                  ),
                ),
              ],
              if (onRemove != null) ...[
                SizedBox(width: adaptive.space(5)),
                InkWell(
                  onTap: onRemove,
                  customBorder: const CircleBorder(),
                  child: Padding(
                    padding: EdgeInsets.all(adaptive.space(2)),
                    child: TrIcon(LucideIcons.x, size: 13, color: ui.muted),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!interactive) content = ExcludeSemantics(child: content);
    if (tooltip != null && tooltip!.isNotEmpty) {
      content = TrTooltip(tooltip!, child: content);
    }
    return content;
  }
}
