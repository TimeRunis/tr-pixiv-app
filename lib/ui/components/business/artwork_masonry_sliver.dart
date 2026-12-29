import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../data/models.dart';
import 'artwork_card.dart';

/// 作品瀑布流。它直接作为 sliver 放进页面的 [CustomScrollView]，复用框架
/// [TrMasonrySliver] 的列宽计算与重排动画；卡片高度由作品画幅决定。
class ArtworkMasonrySliver extends StatelessWidget {
  const ArtworkMasonrySliver({
    super.key,
    required this.items,
    required this.onOpen,
    this.minWidth = 188,
    this.maxColumns = 5,
    this.gap = 16,
    this.cardKeyPrefix = 'artwork',
    this.enableAuthorLink = true,
  });

  final List<Artwork> items;
  final ValueChanged<Artwork> onOpen;
  final double minWidth;
  final double gap;
  final int maxColumns;
  final String cardKeyPrefix;
  final bool enableAuthorLink;

  @override
  Widget build(BuildContext context) => TrMasonrySliver(
    itemCount: items.length,
    minWidth: minWidth,
    maxColumns: maxColumns,
    gap: gap,
    animation: TrMasonryAnimation.reflow,
    itemBuilder: (context, index) {
      final artwork = items[index];
      return ArtworkCard(
        key: ValueKey('$cardKeyPrefix-${artwork.id}'),
        artwork: artwork,
        onTap: () => onOpen(artwork),
        enableAuthorLink: enableAuthorLink,
      );
    },
  );
}
