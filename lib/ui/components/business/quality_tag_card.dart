import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../data/models.dart';

class QualityTagCard extends StatelessWidget {
  const QualityTagCard({super.key, required this.tag, required this.onTap});

  final TagSuggestion tag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    return TrCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: adaptive.componentSize(29),
                height: adaptive.componentSize(29),
                decoration: BoxDecoration(
                  color: context.selectionTint,
                  borderRadius: BorderRadius.circular(
                    adaptive.componentSize(9),
                  ),
                ),
                child: TrIcon(
                  LucideIcons.bookmark,
                  size: 14,
                  color: context.accent,
                ),
              ),
              const Spacer(),
              TrIcon(LucideIcons.arrowUpRight, size: 15, color: ui.muted),
            ],
          ),
          SizedBox(height: adaptive.space(11)),
          TrText(
            tag.displayName,
            style: TextStyle(
              color: ui.ink,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: adaptive.space(4)),
          TrText(
            tag.note ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: ui.caption.copyWith(fontSize: 12.2, height: 1.45),
          ),
          SizedBox(height: adaptive.space(8)),
          TrText(
            tag.tag,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: ui.muted),
          ),
        ],
      ),
    );
  }
}
