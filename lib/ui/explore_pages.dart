import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../app.dart';
import '../data/models.dart';
import '../data/pixiv_client.dart';
import 'artwork_page.dart';
import 'widgets.dart';
import 'window_chrome.dart';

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
          : TrAppBar(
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
          final side = math.max(width < 640 ? 16.0 : 28.0, (width - 1320) / 2);
          return NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: ArtworkScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 18, side, 14),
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
                        const SizedBox(height: 14),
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
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_loading && _items.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 4, side, 12),
                    sliver: SliverToBoxAdapter(
                      child: ArtworkSkeletonGrid(
                        minWidth: width < 640 ? 140 : 182,
                      ),
                    ),
                  )
                else if (_items.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 8, side, 12),
                    sliver: SliverToBoxAdapter(
                      child: SizedBox(
                        height: 320,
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
                    18,
                    side,
                    34 + MediaQuery.paddingOf(context).bottom,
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
    if (_loading && _items.isNotEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(child: TrBusy(size: 17)),
      );
    }
    if (_error != null && _items.isNotEmpty) {
      return TrErrorLine('加载更多失败：$_error', retry: _load);
    }
    if (!_hasMore && _items.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: TrText(
          '这个榜单已经到底了',
          textAlign: TextAlign.center,
          style: context.ui.caption,
        ),
      );
    }
    if (_items.isEmpty) return const SizedBox(height: 12);
    return Center(
      child: TextButton(onPressed: _load, child: const TrText('加载更多')),
    );
  }
}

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
          : TrAppBar(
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
          final side = math.max(width < 640 ? 16.0 : 28.0, (width - 1320) / 2);
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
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
                padding: EdgeInsets.fromLTRB(side, 18, side, 0),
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
                  14,
                  side,
                  34 + MediaQuery.paddingOf(context).bottom,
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
