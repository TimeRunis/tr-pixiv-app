import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../app.dart';
import '../core/app_controller.dart';
import '../data/curated_tags.dart';
import '../data/models.dart';
import '../data/pixiv_client.dart';
import 'artwork_page.dart';
import 'widgets.dart';

class _SearchOptions {
  const _SearchOptions({
    this.order = SearchOrder.newest,
    this.match = SearchMatch.tag,
    this.type = SearchType.all,
    this.rating = ContentRating.safe,
  });

  final SearchOrder order;
  final SearchMatch match;
  final SearchType type;
  final ContentRating rating;

  _SearchOptions copyWith({
    SearchOrder? order,
    SearchMatch? match,
    SearchType? type,
    ContentRating? rating,
  }) => _SearchOptions(
    order: order ?? this.order,
    match: match ?? this.match,
    type: type ?? this.type,
    rating: rating ?? this.rating,
  );

  bool sameAs(_SearchOptions other) =>
      order == other.order &&
      match == other.match &&
      type == other.type &&
      rating == other.rating;

  @override
  bool operator ==(Object other) => other is _SearchOptions && sameAs(other);

  @override
  int get hashCode => Object.hash(order, match, type, rating);

  String get summary =>
      '${match.label} · ${order.label} · ${type.label} · ${rating.label}';
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.initialQuery});

  /// 从作品标签页进入时，自动搜索这个关键词。
  final String? initialQuery;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final TextEditingController _queryController;
  late final FocusNode _focusNode;

  _SearchOptions _options = const _SearchOptions();
  final List<Artwork> _items = [];
  List<String> _relatedTags = const [];
  int? _total;
  int _page = 0;
  int _generation = 0;
  bool _hasMore = false;
  bool _loading = false;
  bool _searched = false;
  bool _started = false;
  bool _loadMoreScheduled = false;
  String? _activeKeyword;
  String? _error;
  String? _inputError;

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController(text: widget.initialQuery ?? '');
    _focusNode = FocusNode();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final initial = widget.initialQuery?.trim() ?? '';
    if (initial.isNotEmpty) {
      // 首帧构建期间控制器会通知 AppScope，因此把自动搜索推迟到帧结束。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _search(initial, reset: true);
      });
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  _SearchOptions get _usableOptions {
    final controller = AppScope.read(context);
    if (_options.rating == ContentRating.r18 &&
        !(controller.signedIn && controller.allowR18)) {
      return _options.copyWith(rating: ContentRating.safe);
    }
    return _options;
  }

  Future<void> _search(
    String raw, {
    bool reset = true,
    bool loadMore = false,
  }) async {
    final keyword = raw.trim();
    if (keyword.isEmpty) {
      setState(() => _inputError = '请输入标签、作品名或画师名。');
      _focusNode.requestFocus();
      return;
    }
    if (loadMore && (_loading || !_hasMore || !_searched)) return;
    if (!reset && !loadMore) return;

    final queryKeyword = reset ? keyword : (_activeKeyword ?? keyword);
    final targetPage = reset ? 1 : _page + 1;
    final options = _usableOptions;
    final generation = reset ? ++_generation : _generation;
    if (reset) {
      _queryController.value = TextEditingValue(
        text: keyword,
        selection: TextSelection.collapsed(offset: keyword.length),
      );
      FocusManager.instance.primaryFocus?.unfocus();
    }
    setState(() {
      _options = options;
      _inputError = null;
      _error = null;
      _loading = true;
      if (reset) {
        _searched = true;
        _activeKeyword = keyword;
        _items.clear();
        _relatedTags = const [];
        _total = null;
        _page = 0;
        _hasMore = false;
      }
    });
    if (reset) {
      unawaited(AppScope.read(context).addSearch(keyword));
    }
    try {
      final page = await AppScope.read(context).api.search(
        SearchQuery(
          keyword: queryKeyword,
          page: targetPage,
          order: options.order,
          match: options.match,
          type: options.type,
          rating: options.rating,
        ),
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        if (reset) {
          _items
            ..clear()
            ..addAll(page.items);
        } else {
          final known = _items.map((item) => item.id).toSet();
          _items.addAll(page.items.where((item) => known.add(item.id)));
        }
        _page = targetPage;
        _total = page.total;
        _hasMore = page.hasMore;
        _relatedTags = page.relatedTags;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = errorMessage(error);
        if (reset) {
          _items.clear();
          _relatedTags = const [];
          _total = null;
          _hasMore = false;
        }
      });
    }
  }

  void _useKeyword(String keyword) {
    final value = keyword.trim();
    if (value.isEmpty) return;
    _queryController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _search(value, reset: true);
  }

  Future<void> _openFilters() async {
    final controller = AppScope.read(context);
    final allowR18 = controller.signedIn && controller.allowR18;
    final current = _usableOptions;
    final next = await showTrPanel<_SearchOptions>(
      context: context,
      builder: (dialogContext) => TrPanelDialog(
        '搜索筛选',
        _SearchFilterForm(initial: current, allowR18: allowR18),
      ),
    );
    if (!mounted || next == null) return;
    final changed = next != _options;
    setState(() => _options = next);
    if (changed && _searched && _activeKeyword != null) {
      _search(_activeKeyword!, reset: true);
    }
  }

  Future<Iterable<TagSuggestion>> _autocomplete(TextEditingValue value) async {
    final text = value.text;
    final token = activeTagToken(text).trim();
    if (token.isEmpty) return const <TagSuggestion>[];
    final local = localTagSuggestions(text);
    if (token.length > 32) return local;
    await Future<void>.delayed(const Duration(milliseconds: 160));
    if (!mounted) return local;
    try {
      final remote = await AppScope.read(context).api.autocomplete(token);
      return mergeTagSuggestions(local, remote, limit: 10);
    } catch (_) {
      // 在线联想失败时仍保留内置候选，不打断输入。
      return local;
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (_searched &&
        _hasMore &&
        !_loading &&
        !_loadMoreScheduled &&
        notification.metrics.extentAfter < 680) {
      _loadMoreScheduled = true;
      // 滚动通知可能在布局阶段派发，推迟到帧结束后再发起请求。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadMoreScheduled = false;
        if (mounted && _searched && _hasMore && !_loading) {
          _search(_activeKeyword ?? '', reset: false, loadMore: true);
        }
      });
    }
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
    final options = _usableOptions;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final baseSide = width < 640 ? 16.0 : (width < 1100 ? 24.0 : 34.0);
        final side = math.max(baseSide, (width - 1320) / 2);
        return NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ArtworkScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 26, side, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TrText(
                        '搜索',
                        style: context.ui.heading.copyWith(
                          fontSize: 30,
                          letterSpacing: -0.9,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TrText(
                        '用精选标签找灵感，输入时自动补全内置标签与 pixiv 在线联想。',
                        style: context.ui.caption.copyWith(
                          fontSize: 13.5,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _buildSearchField()),
                          const SizedBox(width: 10),
                          TrButton(
                            '搜索',
                            icon: LucideIcons.search,
                            onPressed: () => _search(_queryController.text),
                          ),
                        ],
                      ),
                      if (_inputError != null) ...[
                        const SizedBox(height: 8),
                        TrText(
                          _inputError!,
                          style: TextStyle(
                            color: context.ui.danger,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TrButton(
                            options.summary,
                            style: TrButtonStyle.secondary,
                            icon: LucideIcons.slidersHorizontal,
                            onPressed: _openFilters,
                          ),
                          if (controller.signedIn && controller.allowR18)
                            TrText('已开启 R-18 筛选权限', style: context.ui.caption)
                          else
                            TrText('默认仅搜索全年龄内容', style: context.ui.caption),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (!_searched)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    26,
                    side,
                    38 + MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _SearchLanding(
                      controller: controller,
                      onUseKeyword: _useKeyword,
                    ),
                  ),
                )
              else ...[
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 22, side, 14),
                  sliver: SliverToBoxAdapter(
                    child: _buildResultSummary(options),
                  ),
                ),
                if (_loading && _items.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 2, side, 12),
                    sliver: SliverToBoxAdapter(
                      child: ArtworkSkeletonGrid(
                        minWidth: width < 640 ? 140 : 182,
                      ),
                    ),
                  )
                else if (_items.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 4, side, 12),
                    sliver: SliverToBoxAdapter(
                      child: SizedBox(
                        height: 310,
                        child: _error == null
                            ? TrEmptyView(
                                '没有找到相关作品',
                                hint: '试试更短的标签、检查拼写，或切换匹配方式与作品类型。',
                                icon: LucideIcons.imageOff,
                                action: TrButton(
                                  '修改筛选',
                                  style: TrButtonStyle.secondary,
                                  icon: LucideIcons.slidersHorizontal,
                                  onPressed: _openFilters,
                                ),
                              )
                            : TrEmptyView(
                                '搜索没有完成',
                                hint: _error,
                                icon: LucideIcons.circleAlert,
                                action: TrButton(
                                  '重试',
                                  icon: LucideIcons.refreshCw,
                                  onPressed: () => _search(
                                    _activeKeyword ?? '',
                                    reset: true,
                                  ),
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
                      cardKeyPrefix: 'search-artwork',
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    16,
                    side,
                    36 + MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: SliverToBoxAdapter(child: _buildFooter()),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildSearchField() => LayoutBuilder(
    builder: (context, constraints) => RawAutocomplete<TagSuggestion>(
      textEditingController: _queryController,
      focusNode: _focusNode,
      displayStringForOption: (option) => option.tag,
      optionsBuilder: _autocomplete,
      onSelected: (option) => _search(option.tag, reset: true),
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) =>
          TrSearchField(
            controller: controller,
            focusNode: focusNode,
            hint: '搜索标签、作品名或画师名…',
            onChanged: (_) {
              if (_inputError != null) {
                setState(() => _inputError = null);
              }
            },
            onSubmitted: (text) => _search(text, reset: true),
          ),
      optionsViewBuilder: (context, onSelected, options) => _TagOptionsOverlay(
        options: options.toList(growable: false),
        onSelected: onSelected,
        width: constraints.maxWidth,
      ),
    ),
  );

  Widget _buildResultSummary(_SearchOptions options) {
    final ui = context.ui;
    final title = _activeKeyword ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 10,
          runSpacing: 4,
          children: [
            TrText(
              '“$title” 的搜索结果',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: ui.ink,
              ),
            ),
            if (_total != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: TrText('共 $_total 件', style: ui.caption),
              ),
            if (_loading && _items.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 2, left: 2),
                child: TrBusy(size: 15),
              ),
          ],
        ),
        if (_relatedTags.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TrText('相关标签', style: ui.caption),
              for (final tag in _relatedTags.take(12))
                TagPill(label: tag, dense: true, onTap: () => _useKeyword(tag)),
            ],
          ),
        ],
      ],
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
      return TrErrorLine(
        '加载更多失败：$_error',
        retry: () => _search(_activeKeyword ?? '', reset: true),
      );
    }
    if (!_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: TrText(
          '已经看完了本次搜索的全部结果。',
          textAlign: TextAlign.center,
          style: ui.caption,
        ),
      );
    }
    return Center(
      child: TextButton(
        onPressed: () =>
            _search(_activeKeyword ?? '', reset: false, loadMore: true),
        child: const TrText('加载更多'),
      ),
    );
  }
}

class _SearchLanding extends StatelessWidget {
  const _SearchLanding({required this.controller, required this.onUseKeyword});

  final AppController controller;
  final ValueChanged<String> onUseKeyword;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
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
              child: const TrText('清空'),
            ),
          ),
          const SizedBox(height: 12),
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
          const SizedBox(height: 30),
        ],
        SectionHeader(
          title: '高收藏精选',
          subtitle: '用 pixiv 常见的收藏数标签，直接找到经得起回看的作品',
          icon: LucideIcons.badgeCheck,
        ),
        const SizedBox(height: 12),
        TrGrid(
          minWidth: 150,
          maxColumns: 5,
          gap: 12,
          children: [
            for (final tag in quality)
              _QualityTagCard(
                key: ValueKey('quality-${tag.tag}'),
                tag: tag,
                onTap: () => onUseKeyword(tag.tag),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TrText(
          '收藏数标签由投稿者自行添加；收藏门槛越高，样本越少，也越接近大众口碑。',
          style: ui.caption.copyWith(height: 1.5),
        ),
        const SizedBox(height: 30),
        for (final category in curatedCategories)
          if (category.id != 'quality') ...[
            SectionHeader(
              title: category.title,
              subtitle: category.subtitle,
              icon: categoryIcons[category.id],
            ),
            const SizedBox(height: 12),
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
            const SizedBox(height: 28),
          ],
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ui.soft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.info, size: 16, color: ui.muted),
              const SizedBox(width: 9),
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

class _QualityTagCard extends StatelessWidget {
  const _QualityTagCard({super.key, required this.tag, required this.onTap});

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
                child: Icon(
                  LucideIcons.bookmark,
                  size: 14,
                  color: context.accent,
                ),
              ),
              const Spacer(),
              Icon(LucideIcons.arrowUpRight, size: 15, color: ui.muted),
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

class _TagOptionsOverlay extends StatelessWidget {
  const _TagOptionsOverlay({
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
    return Align(
      alignment: Alignment.topLeft,
      child: Material(
        color: ui.canvas,
        elevation: 5,
        shadowColor: Colors.black26,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: ui.line),
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: width,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 384),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 6),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: ui.soft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            option.curated ? LucideIcons.tags : LucideIcons.tag,
                            size: 15,
                            color: option.curated ? context.accent : ui.muted,
                          ),
                        ),
                        const SizedBox(width: 11),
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
                                    const SizedBox(width: 7),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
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
                                const SizedBox(height: 2),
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
                        const SizedBox(width: 8),
                        Icon(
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

class _SearchFilterForm extends StatefulWidget {
  const _SearchFilterForm({required this.initial, required this.allowR18});

  final _SearchOptions initial;
  final bool allowR18;

  @override
  State<_SearchFilterForm> createState() => _SearchFilterFormState();
}

class _SearchFilterFormState extends State<_SearchFilterForm> {
  late SearchOrder _order;
  late SearchMatch _match;
  late SearchType _type;
  late ContentRating _rating;

  @override
  void initState() {
    super.initState();
    _order = widget.initial.order;
    _match = widget.initial.match;
    _type = widget.initial.type;
    _rating = widget.allowR18 ? widget.initial.rating : ContentRating.safe;
  }

  void _reset() {
    setState(() {
      _order = SearchOrder.newest;
      _match = SearchMatch.tag;
      _type = SearchType.all;
      _rating = ContentRating.safe;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    Widget group(String title, String hint, Widget chips, {String? footnote}) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TrText(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: ui.ink,
              ),
            ),
            const SizedBox(height: 3),
            TrText(hint, style: ui.caption.copyWith(fontSize: 12)),
            const SizedBox(height: 9),
            chips,
            if (footnote != null) ...[
              const SizedBox(height: 7),
              TrText(
                footnote,
                style: ui.caption.copyWith(fontSize: 12, height: 1.45),
              ),
            ],
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 14),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        group(
          '匹配方式',
          '决定关键词如何匹配作品',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in SearchMatch.values)
                TrTooltip(
                  value.description,
                  child: TagPill(
                    label: value.label,
                    selected: _match == value,
                    onTap: () => setState(() => _match = value),
                  ),
                ),
            ],
          ),
        ),
        group(
          '排序',
          '按发布时间或人气排序',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in SearchOrder.values)
                TrTooltip(
                  value == SearchOrder.popular
                      ? '按人气排序；需要 pixiv Premium 账号'
                      : '按${value.label}发布时间排序',
                  child: TagPill(
                    label: value == SearchOrder.popular
                        ? '${value.label}（Premium）'
                        : value.label,
                    selected: _order == value,
                    onTap: () => setState(() => _order = value),
                  ),
                ),
            ],
          ),
        ),
        group(
          '作品类型',
          '在插画、动图和漫画之间筛选',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in SearchType.values)
                TagPill(
                  label: value.label,
                  selected: _type == value,
                  onTap: () => setState(() => _type = value),
                ),
            ],
          ),
        ),
        group(
          '内容分级',
          '默认始终为全年龄',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in ContentRating.values)
                Opacity(
                  opacity: value == ContentRating.r18 && !widget.allowR18
                      ? 0.55
                      : 1,
                  child: TrTooltip(
                    value == ContentRating.r18 && !widget.allowR18
                        ? '需要先登录 pixiv，并在设置中开启 R-18 搜索'
                        : value == ContentRating.r18
                        ? '仅显示 R-18 作品'
                        : '只显示全年龄作品',
                    child: TagPill(
                      label: value.label,
                      selected: _rating == value,
                      enabled: value != ContentRating.r18 || widget.allowR18,
                      onTap: value == ContentRating.r18 && !widget.allowR18
                          ? null
                          : () => setState(() => _rating = value),
                    ),
                  ),
                ),
            ],
          ),
          footnote: widget.allowR18
              ? 'R-18 结果可能包含成人内容，请确认你已达到所在地区的法定年龄，并遵守当地法律。'
              : 'R-18 搜索需要先在「设置」中登录 pixiv 并开启「允许搜索 R-18 内容」。',
        ),
        Row(
          children: [
            TrButton('恢复默认', style: TrButtonStyle.ghost, onPressed: _reset),
            const Spacer(),
            TrButton(
              '应用筛选',
              icon: LucideIcons.check,
              onPressed: () => Navigator.of(context).pop(
                _SearchOptions(
                  order: _order,
                  match: _match,
                  type: _type,
                  rating: _rating,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
