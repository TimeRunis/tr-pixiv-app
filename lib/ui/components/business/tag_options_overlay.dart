import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../data/curated_tags.dart';
import '../../../data/models.dart';

class TagOptionsOverlay extends StatelessWidget {
  const TagOptionsOverlay({
    super.key,
    required this.options,
    required this.onSelected,
    required this.width,
  });

  final List<TagSuggestion> options;
  final ValueChanged<TagSuggestion> onSelected;
  final double width;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    return Align(
      alignment: Alignment.topLeft,
      child: Material(
        color: ui.canvas,
        elevation: 5,
        shadowColor: Colors.black26,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: ui.line),
          borderRadius: BorderRadius.circular(adaptive.componentSize(16)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: width,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 384),
            child: ListView.builder(
              padding: EdgeInsets.symmetric(vertical: adaptive.space(6)),
              shrinkWrap: true,
              itemCount: options.length,
              itemBuilder: (context, index) {
                final option = options[index];
                final category = option.category == null
                    ? null
                    : categoryById(option.category);
                final subtitleParts = <String>[];
                if (option.displayName != option.tag) {
                  subtitleParts.add(option.tag);
                }
                if (option.curated) {
                  if (category != null) subtitleParts.add(category.title);
                  if (option.note != null) subtitleParts.add(option.note!);
                } else {
                  if (option.translation != null &&
                      option.translation != option.tag &&
                      option.translation != option.displayName) {
                    subtitleParts.add(option.translation!);
                  }
                  if (option.romaji != null) subtitleParts.add(option.romaji!);
                  if (subtitleParts.isEmpty) subtitleParts.add('pixiv 标签');
                }
                return InkWell(
                  key: ValueKey('tag-option-${option.tag}'),
                  onTap: () => onSelected(option),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: adaptive.space(14),
                      vertical: adaptive.space(9),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: adaptive.componentSize(32),
                          height: adaptive.componentSize(32),
                          decoration: BoxDecoration(
                            color: ui.soft,
                            borderRadius: BorderRadius.circular(
                              adaptive.componentSize(10),
                            ),
                          ),
                          child: TrIcon(
                            option.curated ? LucideIcons.tags : LucideIcons.tag,
                            size: 15,
                            color: option.curated ? context.accent : ui.muted,
                          ),
                        ),
                        SizedBox(width: adaptive.space(11)),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: TrText(
                                      option.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: ui.ink,
                                      ),
                                    ),
                                  ),
                                  if (option.curated) ...[
                                    SizedBox(width: adaptive.space(7)),
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: adaptive.space(6),
                                        vertical: adaptive.space(2),
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.selectionTint,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: TrText(
                                        '精选',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: context.accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (subtitleParts.isNotEmpty) ...[
                                SizedBox(height: adaptive.space(2)),
                                TrText(
                                  subtitleParts.join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ui.caption.copyWith(fontSize: 12),
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(width: adaptive.space(8)),
                        TrIcon(
                          LucideIcons.arrowUpRight,
                          size: 14,
                          color: ui.muted,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
