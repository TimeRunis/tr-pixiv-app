import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../app.dart';
import '../../data/models.dart';
import '../components/business/artwork_masonry_sliver.dart';
import '../components/common/artwork_scroll_view.dart';
import '../components/common/section_header.dart';
import '../shell/window_chrome.dart';
import 'artwork_page.dart';

class RecentArtworksPage extends StatelessWidget {
  const RecentArtworksPage({super.key});

  void _openArtwork(BuildContext context, Artwork artwork) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArtworkPage(artworkId: artwork.id, preview: artwork),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final items = controller.recentArtworks;
    final isWindows = defaultTargetPlatform == TargetPlatform.windows;
    final page = Scaffold(
      appBar: isWindows
          ? null
          : TrAppBar.adaptive(
              context,
              '最近浏览',
              leading: TrToolButton(
                LucideIcons.arrowLeft,
                '返回发现页',
                () => Navigator.of(context).pop(),
              ),
            ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final adaptive = context.trAdaptive;
          final side = math.max(width < 640 ? 16.0 : 28.0, (width - 1320) / 2);
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(adaptive.space(24)),
                child: TrEmptyView(
                  '还没有浏览记录',
                  hint: '打开任意作品后，它会出现在这里。',
                  icon: LucideIcons.history,
                ),
              ),
            );
          }
          return ArtworkScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, adaptive.space(18), side, 0),
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(
                    title: '最近浏览',
                    subtitle: '共 ${items.length} 件作品',
                    icon: LucideIcons.history,
                    trailing: TrToolButton(
                      LucideIcons.trash2,
                      '清空记录',
                      items.isEmpty ? null : controller.clearRecent,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  side,
                  adaptive.space(14),
                  side,
                  adaptive.space(34) + MediaQuery.paddingOf(context).bottom,
                ),
                sliver: ArtworkMasonrySliver(
                  items: items,
                  onOpen: (artwork) => _openArtwork(context, artwork),
                  minWidth: width < 640 ? 140 : 182,
                  maxColumns: 5,
                  cardKeyPrefix: 'recent-artwork',
                ),
              ),
            ],
          );
        },
      ),
    );
    if (!isWindows) return page;
    return AppWindowChrome(
      section: '最近浏览',
      onBack: () => Navigator.of(context).pop(),
      child: page,
    );
  }
}
