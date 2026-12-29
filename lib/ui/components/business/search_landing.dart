import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/controllers/app_controller.dart';
import '../../../data/curated_tags.dart';
import '../common/section_header.dart';
import '../common/tag_pill.dart';
import 'quality_tag_card.dart';

class SearchLanding extends StatelessWidget {
  const SearchLanding({
    super.key,
    required this.controller,
    required this.onUseKeyword,
  });

  final AppController controller;
  final ValueChanged<String> onUseKeyword;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final history = controller.searchHistory;
    final quality = tagsInCategory('quality');
    final categoryIcons = <String, IconData>{
      'quality': LucideIcons.badgeCheck,
      'style': LucideIcons.palette,
      'light': LucideIcons.sun,
      'theme': LucideIcons.image,
      'ip': LucideIcons.sparkles,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (history.isNotEmpty) ...[
          SectionHeader(
            title: '最近搜索',
            subtitle: '点击即可再次搜索',
            icon: LucideIcons.history,
            trailing: TextButton(
              onPressed: controller.clearSearchHistory,
              child: const TrText('清空', autoContrast: false),
            ),
          ),
          SizedBox(height: adaptive.space(12)),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final keyword in history)
                TagPill(
                  label: keyword,
                  icon: LucideIcons.search,
                  tooltip: '再次搜索 $keyword',
                  onTap: () => onUseKeyword(keyword),
                  onRemove: () => controller.removeSearch(keyword),
                ),
            ],
          ),
          SizedBox(height: adaptive.space(30)),
        ],
        SectionHeader(
          title: '高收藏精选',
          subtitle: '用 pixiv 常见的收藏数标签，直接找到经得起回看的作品',
          icon: LucideIcons.badgeCheck,
        ),
        SizedBox(height: adaptive.space(12)),
        TrGrid(
          minWidth: 150,
          maxColumns: 5,
          gap: 12,
          children: [
            for (final tag in quality)
              QualityTagCard(
                key: ValueKey('quality-${tag.tag}'),
                tag: tag,
                onTap: () => onUseKeyword(tag.tag),
              ),
          ],
        ),
        SizedBox(height: adaptive.space(12)),
        TrText(
          '收藏数标签由投稿者自行添加；收藏门槛越高，样本越少，也越接近大众口碑。',
          style: ui.caption.copyWith(height: 1.5),
        ),
        SizedBox(height: adaptive.space(30)),
        for (final category in curatedCategories)
          if (category.id != 'quality') ...[
            SectionHeader(
              title: category.title,
              subtitle: category.subtitle,
              icon: categoryIcons[category.id],
            ),
            SizedBox(height: adaptive.space(12)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in tagsInCategory(category.id))
                  TagPill(
                    label: tag.displayName,
                    trailingLabel: tag.displayName == tag.tag ? null : tag.tag,
                    tooltip: tag.note ?? tag.tag,
                    onTap: () => onUseKeyword(tag.tag),
                  ),
              ],
            ),
            SizedBox(height: adaptive.space(28)),
          ],
        Container(
          padding: EdgeInsets.all(adaptive.space(14)),
          decoration: BoxDecoration(
            color: ui.soft,
            borderRadius: BorderRadius.circular(adaptive.componentSize(14)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TrIcon(LucideIcons.info, size: 16, color: ui.muted),
              SizedBox(width: adaptive.space(9)),
              Expanded(
                child: TrText(
                  '点按标签即可搜索。输入时，内置精选与 pixiv 在线联想会一起出现在补全候选里；在线数据不可用时会自动保留本地候选。',
                  style: ui.caption.copyWith(height: 1.6),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
