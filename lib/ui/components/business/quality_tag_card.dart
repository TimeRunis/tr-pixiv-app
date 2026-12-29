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
    return TrCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 29,
                height: 29,
                decoration: BoxDecoration(
                  color: context.selectionTint,
                  borderRadius: BorderRadius.circular(9),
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
          const SizedBox(height: 11),
          TrText(
            tag.displayName,
            style: TextStyle(
              color: ui.ink,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          TrText(
            tag.note ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: ui.caption.copyWith(fontSize: 12.2, height: 1.45),
          ),
          const SizedBox(height: 8),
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
