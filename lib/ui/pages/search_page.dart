import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../app.dart';
import '../../core/utils/search_options.dart';
import '../../data/curated_tags.dart';
import '../../data/models.dart';
import '../../data/pixiv_client.dart';
import '../components/business/artwork_masonry_sliver.dart';
import '../components/business/search_filter_form.dart';
import '../components/business/search_landing.dart';
import '../components/business/tag_options_overlay.dart';
import '../components/common/artwork_scroll_view.dart';
import '../components/common/artwork_skeleton_grid.dart';
import '../components/common/tag_pill.dart';
import 'artwork_page.dart';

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

  SearchOptions _options = const SearchOptions();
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

  SearchOptions get _usableOptions {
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
    final next = await showTrPanel<SearchOptions>(
      context: context,
      builder: (dialogContext) => TrPanelDialog(
        '搜索筛选',
        SearchFilterForm(initial: current, allowR18: allowR18),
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
        final adaptive = context.trAdaptive;
        final baseSide = width < 640 ? 16.0 : (width < 1100 ? 24.0 : 34.0);
        final side = math.max(baseSide, (width - 1320) / 2);
        return NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ArtworkScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, adaptive.space(26), side, 0),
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
                      SizedBox(height: adaptive.space(6)),
                      TrText(
                        '用精选标签找灵感，输入时自动补全内置标签与 pixiv 在线联想。',
                        style: context.ui.caption.copyWith(
                          fontSize: 13.5,
                          height: 1.5,
                        ),
                      ),
                      SizedBox(height: adaptive.space(18)),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _buildSearchField()),
                          SizedBox(width: adaptive.space(10)),
                          TrButton(
                            '搜索',
                            icon: LucideIcons.search,
                            onPressed: () => _search(_queryController.text),
                          ),
                        ],
                      ),
                      if (_inputError != null) ...[
                        SizedBox(height: adaptive.space(8)),
                        TrText(
                          _inputError!,
                          style: TextStyle(
                            color: context.ui.danger,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      SizedBox(height: adaptive.space(12)),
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
                    adaptive.space(26),
                    side,
                    adaptive.space(38) + MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: SearchLanding(
                      controller: controller,
                      onUseKeyword: _useKeyword,
                    ),
                  ),
                )
              else ...[
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    adaptive.space(22),
                    side,
                    adaptive.space(14),
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _buildResultSummary(options),
                  ),
                ),
                if (_loading && _items.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      side,
                      adaptive.space(2),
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
                      adaptive.space(4),
                      side,
                      adaptive.space(12),
                    ),
                    sliver: SliverToBoxAdapter(
                      child: SizedBox(
                        height: adaptive.componentSize(310),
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
                    adaptive.space(16),
                    side,
                    adaptive.space(36) + MediaQuery.paddingOf(context).bottom,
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
      optionsViewBuilder: (context, onSelected, options) => TagOptionsOverlay(
        options: options.toList(growable: false),
        onSelected: onSelected,
        width: constraints.maxWidth,
      ),
    ),
  );

  Widget _buildResultSummary(SearchOptions options) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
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
              variant: TrTextVariant.h5,
              style: TextStyle(color: ui.ink),
            ),
            if (_total != null)
              Padding(
                padding: EdgeInsets.only(bottom: adaptive.space(2)),
                child: TrText('共 $_total 件', style: ui.caption),
              ),
            if (_loading && _items.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(
                  bottom: adaptive.space(2),
                  left: adaptive.space(2),
                ),
                child: TrBusy(size: 15),
              ),
          ],
        ),
        if (_relatedTags.isNotEmpty) ...[
          SizedBox(height: adaptive.space(12)),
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
    final adaptive = context.trAdaptive;
    if (_loading && _items.isNotEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: adaptive.space(18)),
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
        padding: EdgeInsets.symmetric(vertical: adaptive.space(20)),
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
        child: const TrText('加载更多', autoContrast: false),
      ),
    );
  }
}
