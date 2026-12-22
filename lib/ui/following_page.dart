import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../app.dart';
import '../core/app_controller.dart';
import '../data/models.dart';
import '../data/pixiv_client.dart';
import 'artwork_page.dart';
import 'widgets.dart';

/// 「关注」页：展示当前账号已关注画师发布的新作品。
class FollowingPage extends StatefulWidget {
  const FollowingPage({
    super.key,
    required this.onOpenSettings,
    this.active = true,
  });

  final VoidCallback onOpenSettings;
  final bool active;

  @override
  State<FollowingPage> createState() => _FollowingPageState();
}

class _FollowingPageState extends State<FollowingPage> {
  final List<Artwork> _items = [];
  int _page = 0;
  int _generation = 0;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadMoreScheduled = false;
  String? _error;
  String? _scopeKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.active) return;
    _syncScope(AppScope.of(context));
  }

  @override
  void didUpdateWidget(covariant FollowingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      _syncScope(AppScope.read(context));
    }
  }

  void _syncScope(AppController controller) {
    if (!controller.signedIn) {
      if (_scopeKey != null || _items.isNotEmpty) {
        _scopeKey = null;
        _items.clear();
        _page = 0;
        _hasMore = false;
        _loading = false;
        _error = null;
        _generation++;
      }
      return;
    }
    final scopeKey =
        '${controller.sessionId}|${controller.followingR18}|${controller.followRevision}';
    if (_scopeKey == scopeKey) return;
    _scopeKey = scopeKey;
    _items.clear();
    _page = 0;
    _hasMore = true;
    _error = null;
    _loading = true;
    _generation++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(reset: true);
    });
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading && !reset) return;
    if (!reset && !_hasMore) return;
    final controller = AppScope.read(context);
    if (!controller.signedIn) return;
    final generation = reset ? ++_generation : _generation;
    final targetPage = reset ? 1 : _page + 1;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _page = 0;
        _hasMore = true;
      }
    });
    try {
      final page = await controller.api.fetchFollowing(
        page: targetPage,
        includeR18: controller.followingR18,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        final known = _items.map((item) => item.id).toSet();
        _items.addAll(page.items.where((item) => known.add(item.id)));
        _page = targetPage;
        _hasMore = page.hasMore;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = errorMessage(error);
        if (reset) {
          _items.clear();
          _page = 0;
          _hasMore = false;
        }
      });
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical ||
        _loading ||
        !_hasMore ||
        _loadMoreScheduled) {
      return false;
    }
    if (notification.metrics.extentAfter >= 720) return false;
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
    final ui = context.ui;
    if (!controller.signedIn) {
      return _FollowingLoginPrompt(onOpenSettings: widget.onOpenSettings);
    }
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
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                TrText(
                                  '关注',
                                  style: ui.heading.copyWith(
                                    fontSize: 30,
                                    letterSpacing: -0.9,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TrText(
                                  '你关注的画师发布的新作品，按 pixiv 的更新顺序排列。',
                                  style: ui.caption.copyWith(
                                    fontSize: 13.5,
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          TrToolButton(
                            LucideIcons.refreshCw,
                            '刷新关注新作',
                            _loading ? null : () => _load(reset: true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Material(
                        color: ui.soft,
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: TrSwitch(
                          '关注页显示 R-18 内容',
                          key: const ValueKey('following-r18-switch'),
                          value: controller.followingR18,
                          onChanged: controller.setFollowingR18,
                          subtitle: '独立于搜索设置，默认关闭；开启后这里会同时请求全年龄与 R-18 作品。',
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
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
                      height: 340,
                      child: _error == null
                          ? TrEmptyView(
                              '暂时没有关注画师的新作品',
                              hint: '当已关注的画师发布新作时，它们会出现在这里。',
                              icon: LucideIcons.users,
                              action: TrButton(
                                '刷新',
                                style: TrButtonStyle.secondary,
                                icon: LucideIcons.refreshCw,
                                onPressed: () => _load(reset: true),
                              ),
                            )
                          : TrEmptyView(
                              '关注新作加载失败',
                              hint: _error,
                              icon: LucideIcons.circleAlert,
                              action: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  TrButton(
                                    '重试',
                                    icon: LucideIcons.refreshCw,
                                    onPressed: () => _load(reset: true),
                                  ),
                                  TrButton(
                                    '账号与设置',
                                    style: TrButtonStyle.secondary,
                                    onPressed: widget.onOpenSettings,
                                  ),
                                ],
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
                    cardKeyPrefix: 'following-artwork',
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  side,
                  18,
                  side,
                  36 + MediaQuery.paddingOf(context).bottom,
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
      return TrErrorLine('加载更多失败：$_error', retry: () => _load(reset: true));
    }
    if (!_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: TrText(
          '已经看完了已关注画师的全部新作。',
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

class _FollowingLoginPrompt extends StatelessWidget {
  const _FollowingLoginPrompt({required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: context.selectionTint,
                  shape: BoxShape.circle,
                ),
                child: Icon(LucideIcons.users, size: 30, color: context.accent),
              ),
              const SizedBox(height: 18),
              TrText(
                '登录后查看已关注画师的新作',
                textAlign: TextAlign.center,
                style: ui.heading.copyWith(fontSize: 24),
              ),
              const SizedBox(height: 9),
              TrText(
                '连接 pixiv 账号后，这里会按更新时间整理你关注的画师最新发布的作品。全年龄浏览与搜索不需要登录。',
                textAlign: TextAlign.center,
                style: ui.caption.copyWith(fontSize: 13.5, height: 1.6),
              ),
              const SizedBox(height: 20),
              TrButton(
                '去设置登录',
                icon: LucideIcons.logIn,
                onPressed: onOpenSettings,
              ),
              const SizedBox(height: 10),
              TrText(
                '登录后可查看关注新作，也可以在作者主页主动关注或取消关注画师。',
                textAlign: TextAlign.center,
                style: ui.caption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
