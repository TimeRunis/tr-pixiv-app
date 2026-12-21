import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../app.dart';
import '../core/pixiv_link.dart';
import '../data/models.dart';
import '../data/pixiv_client.dart';
import 'artwork_page.dart';
import 'widgets.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({
    super.key,
    required this.onOpenSearch,
    this.active = true,
  });

  final VoidCallback onOpenSearch;
  final bool active;

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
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
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification.metrics.extentAfter >= 720 ||
        _loading ||
        !_hasMore ||
        _loadMoreScheduled) {
      return false;
    }
    // ScrollMetricsNotification 可能在布局阶段派发，此时不能直接 setState。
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

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final recent = controller.recentArtworks;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final baseSide = width < 640 ? 16.0 : (width < 1100 ? 24.0 : 34.0);
        final side = math.max(baseSide, (width - 1320) / 2);
        return NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: TrFastScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 26, side, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _DiscoverHeader(onOpenSearch: widget.onOpenSearch),
                      const SizedBox(height: 20),
                      const _PixivLinkBox(),
                      if (recent.isNotEmpty) ...[
                        const SizedBox(height: 28),
                        SectionHeader(
                          title: '最近浏览',
                          subtitle: '接着上次的灵感继续看',
                          icon: LucideIcons.history,
                          trailing: TextButton(
                            onPressed: controller.clearRecent,
                            child: const TrText('清空'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TrGrid(
                          minWidth: 152,
                          maxColumns: 6,
                          gap: 12,
                          children: [
                            for (final artwork in recent.take(6))
                              _RecentArtworkCard(
                                key: ValueKey('recent-${artwork.id}'),
                                artwork: artwork,
                                onTap: () => _openArtwork(artwork),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 30),
                      SectionHeader(
                        title: 'pixiv 排行榜',
                        subtitle: _mode.description,
                        icon: LucideIcons.trophy,
                        trailing: TrToolButton(
                          LucideIcons.refreshCw,
                          '刷新榜单',
                          () => _load(reset: true),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 470),
                        child: TrCard(
                          padding: const EdgeInsets.all(4),
                          child: TrTabs(
                            [for (final mode in RankingMode.values) mode.label],
                            _mode.index,
                            (index) => _changeMode(RankingMode.values[index]),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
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
                      height: 330,
                      child: _error == null
                          ? TrEmptyView(
                              '这一栏暂时没有作品',
                              hint: '换一个榜单，或者去搜索里发现新的画师。',
                              icon: LucideIcons.imageOff,
                              action: TrButton(
                                '重新加载',
                                style: TrButtonStyle.secondary,
                                icon: LucideIcons.refreshCw,
                                onPressed: () => _load(reset: true),
                              ),
                            )
                          : TrEmptyView(
                              '榜单暂时加载失败',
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
                  padding: EdgeInsets.fromLTRB(side, 2, side, 0),
                  sliver: ArtworkMasonrySliver(
                    items: _items,
                    onOpen: _openArtwork,
                    minWidth: width < 640 ? 140 : 182,
                    maxColumns: 5,
                    cardKeyPrefix: 'discover-artwork',
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  side,
                  18,
                  side,
                  34 + MediaQuery.paddingOf(context).bottom,
                ),
                sliver: SliverToBoxAdapter(child: _buildFooter()),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFooter() {
    final ui = context.ui;
    if (_loading && _items.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: const Center(child: TrBusy(size: 17)),
      );
    }
    if (_error != null && _items.isNotEmpty) {
      return TrErrorLine('加载更多失败：$_error', retry: _load);
    }
    if (!_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: TrText(
          '这一栏已经翻到底了，换个榜单继续发现吧。',
          textAlign: TextAlign.center,
          style: ui.caption,
        ),
      );
    }
    return Center(
      child: TextButton(onPressed: _load, child: const TrText('加载更多')),
    );
  }
}

class _DiscoverHeader extends StatelessWidget {
  const _DiscoverHeader({required this.onOpenSearch});

  final VoidCallback onOpenSearch;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return LayoutBuilder(
      builder: (context, constraints) {
        final heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TrText(
              '发现',
              style: ui.heading.copyWith(fontSize: 30, letterSpacing: -0.9),
            ),
            const SizedBox(height: 6),
            TrText(
              '每天都有值得收藏的画面。从榜单、精选标签或一条 pixiv 链接开始。',
              style: ui.caption.copyWith(fontSize: 13.5, height: 1.5),
            ),
          ],
        );
        if (constraints.maxWidth < 600) return heading;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: heading),
            const SizedBox(width: 16),
            TrButton(
              '按标签搜索',
              style: TrButtonStyle.secondary,
              icon: LucideIcons.tags,
              onPressed: onOpenSearch,
            ),
          ],
        );
      },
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
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: context.selectionTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(LucideIcons.link, size: 18, color: context.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TrText(
                      '直接打开 pixiv 作品',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ui.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    TrText(
                      '粘贴作品链接、手机分享文案或纯数字作品 ID。启动应用时也会自动检查剪贴板。',
                      style: ui.caption.copyWith(height: 1.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TrInput(
                  controller: _controller,
                  hint: 'https://www.pixiv.net/artworks/…',
                  icon: LucideIcons.clipboardPaste,
                  onSubmitted: (_) => _open(),
                  error: _error,
                ),
              ),
              const SizedBox(width: 10),
              TrButton('打开', icon: LucideIcons.arrowUpRight, onPressed: _open),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              TrButton(
                '读取剪贴板',
                style: TrButtonStyle.secondary,
                icon: LucideIcons.clipboard,
                loading: _busy,
                onPressed: _readClipboard,
              ),
              TrText('只会读取文本，不会上传剪贴板内容', style: ui.caption),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecentArtworkCard extends StatelessWidget {
  const _RecentArtworkCard({
    super.key,
    required this.artwork,
    required this.onTap,
  });

  final Artwork artwork;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return TrCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: Hero(
              tag: artwork,
              child: PixivNetworkImage(
                artwork.thumbnailUrl,
                fit: BoxFit.cover,
                cacheWidth: 420,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TrText(
                  artwork.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: ui.ink,
                  ),
                ),
                const SizedBox(height: 3),
                TrText(
                  artwork.displayAuthor,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui.caption.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
