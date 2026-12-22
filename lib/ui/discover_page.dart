import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../app.dart';
import '../core/pixiv_link.dart';
import '../data/models.dart';
import '../data/pixiv_client.dart';
import 'artwork_page.dart';
import 'explore_pages.dart';
import 'widgets.dart';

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
      final baseSide = width < 640 ? 16.0 : (width < 1100 ? 24.0 : 34.0);
      final side = math.max(baseSide, (width - 1320) / 2);
      return NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ArtworkScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 12, side, 0),
              sliver: const SliverToBoxAdapter(child: _PixivLinkBox()),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 14, side, 0),
              sliver: SliverToBoxAdapter(
                child: _ExploreLinks(
                  onOpenRanking: _openRanking,
                  onOpenRecent: _openRecent,
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 28, side, 12),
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
                padding: EdgeInsets.fromLTRB(side, 4, side, 12),
                sliver: SliverToBoxAdapter(
                  child: ArtworkSkeletonGrid(minWidth: width < 640 ? 140 : 182),
                ),
              )
            else if (_items.isEmpty)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 8, side, 12),
                sliver: SliverToBoxAdapter(
                  child: SizedBox(
                    height: 300,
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
  );

  Widget _buildFooter(BuildContext context) {
    final ui = context.ui;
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
          '推荐作品已加载完毕',
          textAlign: TextAlign.center,
          style: ui.caption,
        ),
      );
    }
    if (_items.isEmpty) return const SizedBox(height: 12);
    return Center(
      child: TextButton(onPressed: _load, child: const TrText('加载更多推荐')),
    );
  }
}

class _ExploreLinks extends StatelessWidget {
  const _ExploreLinks({
    required this.onOpenRanking,
    required this.onOpenRecent,
  });

  final VoidCallback onOpenRanking;
  final VoidCallback onOpenRecent;

  @override
  Widget build(BuildContext context) => TrGrid(
    minWidth: 132,
    maxColumns: 2,
    gap: 12,
    children: [
      _ExploreCard(
        title: 'pixiv 排行榜',
        subtitle: '每日榜单与人气作品',
        icon: LucideIcons.trophy,
        onTap: onOpenRanking,
      ),
      _ExploreCard(
        title: '最近浏览',
        subtitle: '继续查看打开过的作品',
        icon: LucideIcons.history,
        onTap: onOpenRecent,
      ),
    ],
  );
}

class _ExploreCard extends StatelessWidget {
  const _ExploreCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return TrCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: context.selectionTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: context.accent),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TrText(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ui.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                TrText(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui.caption.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Icon(LucideIcons.chevronRight, size: 16, color: ui.muted),
        ],
      ),
    );
  }
}

class _PixivLinkBox extends StatefulWidget {
  const _PixivLinkBox();

  @override
  State<_PixivLinkBox> createState() => _PixivLinkBoxState();
}

class _PixivLinkBoxState extends State<_PixivLinkBox> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _open([String? raw]) async {
    final link = parsePixivLink(raw ?? _controller.text);
    if (link == null) {
      setState(() => _error = '没有识别到作品链接，请输入 pixiv 作品链接或纯数字作品 ID。');
      return;
    }
    setState(() => _error = null);
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArtworkPage(artworkId: link.artworkId),
      ),
    );
  }

  Future<void> _readClipboard() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = data?.text?.trim() ?? '';
      if (text.isEmpty) {
        setState(() => _error = '剪贴板里没有文本。');
        return;
      }
      _controller.text = text;
      _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );
      final link = parsePixivLink(text);
      if (link == null) {
        setState(() => _error = '剪贴板里有文本，但没有识别到 pixiv 作品链接。');
        return;
      }
      await _open(link.canonicalUrl);
    } catch (_) {
      if (mounted) {
        setState(() => _error = '读取剪贴板失败，请检查系统权限后重试。');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return TrCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: context.selectionTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  LucideIcons.clipboardPaste,
                  size: 18,
                  color: context.accent,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TrText(
                      '粘贴 pixiv 作品链接',
                      style: TextStyle(
                        color: ui.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    TrText('支持分享文案、完整链接和作品 ID', style: ui.caption),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TrInput(
                  controller: _controller,
                  hint: 'https://www.pixiv.net/artworks/…',
                  onSubmitted: (_) => _open(),
                  error: _error,
                ),
              ),
              const SizedBox(width: 8),
              TrButton('打开', icon: LucideIcons.arrowUpRight, onPressed: _open),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TrButton(
              '读取剪贴板',
              style: TrButtonStyle.secondary,
              icon: LucideIcons.clipboard,
              loading: _busy,
              onPressed: _readClipboard,
            ),
          ),
        ],
      ),
    );
  }
}
