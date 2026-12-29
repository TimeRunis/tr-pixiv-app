import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../app.dart';
import '../../data/models.dart';
import '../../data/pixiv_client.dart';
import '../components/business/artwork_masonry_sliver.dart';
import '../components/common/adaptive_tab_padding.dart';
import '../components/common/artwork_scroll_view.dart';
import '../components/common/artwork_skeleton_grid.dart';
import '../components/common/section_header.dart';
import '../shell/window_chrome.dart';
import 'artwork_page.dart';

class RankingPage extends StatefulWidget {
  const RankingPage({super.key});

  @override
  State<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends State<RankingPage> {
  RankingMode _mode = RankingMode.daily;
  final List<Artwork> _items = [];
  int _nextPage = 1;
  int _generation = 0;
  bool _hasMore = true;
  bool _loading = false;
  bool _started = false;
  bool _loadMoreScheduled = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading && !reset) return;
    if (!reset && !_hasMore) return;
    final generation = ++_generation;
    final targetPage = reset ? 1 : _nextPage;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _nextPage = 1;
        _hasMore = true;
      }
    });
    try {
      final page = await AppScope.read(context).api
          .fetchRanking(mode: _mode, page: targetPage);
      if (!mounted || generation != _generation) return;
      setState(() {
        final known = _items.map((item) => item.id).toSet();
        _items.addAll(page.items.where((item) => known.add(item.id)));
        _nextPage = targetPage + 1;
        _hasMore = page.hasMore;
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

  void _changeMode(RankingMode mode) {
    if (_mode == mode) return;
    setState(() => _mode = mode);
    _load(reset: true);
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
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArtworkPage(artworkId: artwork.id, preview: artwork),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWindows = defaultTargetPlatform == TargetPlatform.windows;
    final page = Scaffold(
      appBar: isWindows
          ? null
          : TrAppBar.adaptive(
              context,
              'pixiv 排行榜',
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
          return NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: ArtworkScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    adaptive.space(18),
                    side,
                    adaptive.space(14),
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SectionHeader(
                          title: _mode.label,
                          subtitle: _mode.description,
                          icon: LucideIcons.trophy,
                          trailing: TrToolButton(
                            LucideIcons.refreshCw,
                            '刷新榜单',
                            () => _load(reset: true),
                          ),
                        ),
                        SizedBox(height: adaptive.space(14)),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 470),
                          child: TrCard(
                            padding: const EdgeInsets.all(4),
                            child: TrTabs(
                              [
                                for (final mode in RankingMode.values)
                                  mode.label,
                              ],
                              _mode.index,
                              (index) => _changeMode(RankingMode.values[index]),
                              tabPaddingBuilder: adaptiveTabPadding,
                            ),
                          ),
                        ),
                      ],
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
                      child: ArtworkSkeletonGrid(
                        minWidth: width < 640 ? 140 : 182,
                      ),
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
                        height: adaptive.componentSize(320),
                        child: TrEmptyView(
                          _error == null ? '排行榜暂无作品' : '排行榜加载失败',
                          hint: _error ?? '换一个榜单类型，或者稍后重试。',
                          icon: _error == null
                              ? LucideIcons.imageOff
                              : LucideIcons.circleAlert,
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
                      cardKeyPrefix: 'ranking-artwork',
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
      ),
    );
    if (!isWindows) return page;
    return AppWindowChrome(
      section: 'pixiv 排行榜',
      onBack: () => Navigator.of(context).pop(),
      child: page,
    );
  }

  Widget _buildFooter(BuildContext context) {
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
          '这个榜单已经到底了',
          textAlign: TextAlign.center,
          style: context.ui.caption,
        ),
      );
    }
    if (_items.isEmpty) return SizedBox(height: adaptive.space(12));
    return Center(
      child: TextButton(
        onPressed: _load,
        child: const TrText('加载更多', autoContrast: false),
      ),
    );
  }
}
