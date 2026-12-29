import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../app.dart';
import '../../data/models.dart';
import '../../data/pixiv_client.dart';
import '../components/business/artwork_masonry_sliver.dart';
import '../components/business/pixiv_link_box.dart';
import '../components/common/artwork_scroll_view.dart';
import '../components/common/artwork_skeleton_grid.dart';
import '../components/common/explore_card.dart';
import '../components/common/section_header.dart';
import 'artwork_page.dart';
import 'ranking_page.dart';
import 'recent_artworks_page.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key, this.active = true});

  final bool active;

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final List<Artwork> _items = [];
  int _generation = 0;
  bool _hasMore = true;
  bool _loading = false;
  bool _started = false;
  bool _loadMoreScheduled = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !widget.active) return;
    _started = true;
    _load(reset: true);
  }

  @override
  void didUpdateWidget(covariant DiscoverPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active || !widget.active || _started) return;
    _started = true;
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading && !reset) return;
    if (!reset && !_hasMore) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _hasMore = true;
      }
    });
    try {
      final page = await AppScope.read(context).api.fetchRecommended();
      if (!mounted || generation != _generation) return;
      setState(() {
        final known = _items.map((item) => item.id).toSet();
        _items.addAll(page.items.where((item) => known.add(item.id)));
        _hasMore = false;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = errorMessage(error);
      });
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical ||
        notification.metrics.extentAfter >= 720 ||
        _loading ||
        !_hasMore ||
        _loadMoreScheduled) {
      return false;
    }
    _loadMoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreScheduled = false;
      if (mounted) _load();
    });
    return false;
  }

  void _openArtwork(Artwork artwork) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArtworkPage(artworkId: artwork.id, preview: artwork),
      ),
    );
  }

  void _openRanking() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const RankingPage()));
  }

  void _openRecent() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const RecentArtworksPage()));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final adaptive = context.trAdaptive;
      final baseSide = width < 640 ? 16.0 : (width < 1100 ? 24.0 : 34.0);
      final side = math.max(baseSide, (width - 1320) / 2);
      return NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ArtworkScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, adaptive.space(12), side, 0),
              sliver: const SliverToBoxAdapter(child: PixivLinkBox()),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, adaptive.space(14), side, 0),
              sliver: SliverToBoxAdapter(child: _buildExploreLinks()),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                side,
                adaptive.space(28),
                side,
                adaptive.space(12),
              ),
              sliver: SliverToBoxAdapter(
                child: SectionHeader(
                  title: '推荐作品',
                  subtitle: 'pixiv 为你推荐的作品',
                  icon: LucideIcons.sparkles,
                  trailing: TrToolButton(
                    LucideIcons.refreshCw,
                    '刷新推荐',
                    () => _load(reset: true),
                  ),
                ),
              ),
            ),
            if (_loading && _items.isEmpty)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  side,
                  adaptive.space(4),
                  side,
                  adaptive.space(12),
                ),
                sliver: SliverToBoxAdapter(
                  child: ArtworkSkeletonGrid(minWidth: width < 640 ? 140 : 182),
                ),
              )
            else if (_items.isEmpty)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  side,
                  adaptive.space(8),
                  side,
                  adaptive.space(12),
                ),
                sliver: SliverToBoxAdapter(
                  child: SizedBox(
                    height: adaptive.componentSize(300),
                    child: _error == null
                        ? TrEmptyView(
                            '暂时没有推荐作品',
                            hint: '稍后再试，或打开排行榜查看更多作品。',
                            icon: LucideIcons.imageOff,
                            action: TrButton(
                              '重试',
                              icon: LucideIcons.refreshCw,
                              onPressed: () => _load(reset: true),
                            ),
                          )
                        : TrEmptyView(
                            '推荐作品加载失败',
                            hint: _error,
                            icon: LucideIcons.circleAlert,
                            action: TrButton(
                              '重试',
                              icon: LucideIcons.refreshCw,
                              onPressed: () => _load(reset: true),
                            ),
                          ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 0, side, 0),
                sliver: ArtworkMasonrySliver(
                  items: _items,
                  onOpen: _openArtwork,
                  minWidth: width < 640 ? 140 : 182,
                  maxColumns: 5,
                  cardKeyPrefix: 'recommended-artwork',
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                side,
                adaptive.space(18),
                side,
                adaptive.space(34) + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverToBoxAdapter(child: _buildFooter(context)),
            ),
          ],
        ),
      );
    },
  );

  Widget _buildFooter(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    if (_loading && _items.isNotEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: adaptive.space(18)),
        child: Center(child: TrBusy(size: 17)),
      );
    }
    if (_error != null && _items.isNotEmpty) {
      return TrErrorLine('加载更多失败：$_error', retry: _load);
    }
    if (!_hasMore && _items.isNotEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: adaptive.space(20)),
        child: TrText(
          '推荐作品已加载完毕',
          textAlign: TextAlign.center,
          style: ui.caption,
        ),
      );
    }
    if (_items.isEmpty) return SizedBox(height: adaptive.space(12));
    return Center(
      child: TextButton(
        onPressed: _load,
        child: const TrText('加载更多推荐', autoContrast: false),
      ),
    );
  }

  Widget _buildExploreLinks() => TrGrid(
    minWidth: 132,
    maxColumns: 2,
    gap: 12,
    children: [
      ExploreCard(
        title: 'pixiv 排行榜',
        subtitle: '每日榜单与人气作品',
        icon: LucideIcons.trophy,
        onTap: _openRanking,
      ),
      ExploreCard(
        title: '最近浏览',
        subtitle: '继续查看打开过的作品',
        icon: LucideIcons.history,
        onTap: _openRecent,
      ),
    ],
  );
}
