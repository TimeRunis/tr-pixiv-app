import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../data/models.dart';
import '../data/pixiv_cache.dart';
import '../data/pixiv_client.dart';
import 'artwork_page.dart';
import 'login_sheet.dart';
import 'widgets.dart';

/// 从作品卡片、作品详情或关注页进入某个画师的 pixiv 主页。
void openAuthorPage(
  BuildContext context, {
  required String authorId,
  String? authorName,
  String? authorAvatarUrl,
}) {
  if (authorId.trim().isEmpty) return;
  FocusManager.instance.primaryFocus?.unfocus();
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AuthorPage(
        userId: authorId,
        previewName: authorName,
        previewAvatarUrl: authorAvatarUrl,
      ),
    ),
  );
}

/// 画师主页：公开资料、作品分页、关注 / 取消关注。
class AuthorPage extends StatefulWidget {
  const AuthorPage({
    super.key,
    required this.userId,
    this.previewName,
    this.previewAvatarUrl,
  });

  final String userId;
  final String? previewName;
  final String? previewAvatarUrl;

  @override
  State<AuthorPage> createState() => _AuthorPageState();
}

class _AuthorPageState extends State<AuthorPage> {
  UserProfile? _profile;
  bool _profileLoading = true;
  String? _profileError;

  final List<Artwork> _works = [];
  int _totalWorks = 0;
  int? _nextOffset;
  bool _worksLoading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _loadMoreScheduled = false;
  String? _worksError;

  int _generation = 0;
  bool _started = false;
  bool _followBusy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  Future<void> _refresh() async {
    final generation = ++_generation;
    setState(() {
      _profileLoading = true;
      _profileError = null;
      _worksLoading = true;
      _loadingMore = false;
      _worksError = null;
      _works.clear();
      _totalWorks = 0;
      _nextOffset = null;
      _hasMore = true;
    });
    unawaited(_fetchProfile(generation));
    unawaited(_fetchWorks(generation, offset: 0, append: false));
  }

  Future<void> _fetchProfile(int generation) async {
    try {
      final profile = await AppScope.read(context).api
          .fetchUserProfile(widget.userId);
      if (!mounted || generation != _generation) return;
      setState(() {
        _profile = profile;
        _profileLoading = false;
        _profileError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _profileLoading = false;
        _profileError = errorMessage(error);
      });
    }
  }

  Future<void> _fetchWorks(
    int generation, {
    required int offset,
    required bool append,
  }) async {
    try {
      final page = await AppScope.read(context).api
          .fetchUserWorks(widget.userId, offset: offset);
      if (!mounted || generation != _generation) return;
      setState(() {
        if (!append) _works.clear();
        final known = _works.map((item) => item.id).toSet();
        _works.addAll(page.items.where((item) => known.add(item.id)));
        _totalWorks = page.total;
        _nextOffset = page.nextOffset;
        _hasMore = page.nextOffset != null;
        _worksLoading = false;
        _loadingMore = false;
        _worksError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _worksLoading = false;
        _loadingMore = false;
        _worksError = errorMessage(error);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_worksLoading || _loadingMore || !_hasMore) return;
    final next = _nextOffset;
    if (next == null) return;
    final generation = _generation;
    setState(() {
      _loadingMore = true;
      _worksError = null;
    });
    await _fetchWorks(generation, offset: next, append: true);
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical ||
        _worksLoading ||
        _loadingMore ||
        !_hasMore ||
        _loadMoreScheduled) {
      return false;
    }
    if (notification.metrics.extentAfter >= 720) return false;
    _loadMoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreScheduled = false;
      if (mounted) unawaited(_loadMore());
    });
    return false;
  }

  Future<void> _reloadProfileOnly() async {
    final generation = _generation;
    if (mounted) {
      setState(() {
        _profileLoading = true;
        _profileError = null;
      });
    }
    await _fetchProfile(generation);
  }

  Future<void> _toggleFollow() async {
    final controller = AppScope.read(context);
    var profile = _profile;
    if (profile == null || _followBusy || profile.isBlocking) return;

    if (!controller.signedIn) {
      final ok = await showPixivLoginDialog(context);
      if (!ok || !mounted) return;
      showTrToast(context, '已登录 pixiv，请再点一次「关注」。');
      await _reloadProfileOnly();
      return;
    }

    if (profile.isFollowed) {
      final confirmed = await showTrConfirm(
        context,
        '取消关注 ${profile.displayName}？',
        '取消关注后，这位画师的新作将不再出现在你的关注页。',
        '取消关注',
      );
      if (!confirmed || !mounted) return;
    }

    setState(() => _followBusy = true);
    try {
      if (profile.isFollowed) {
        await controller.unfollowUser(profile.id);
        if (!mounted) return;
        setState(() => _profile = profile.copyWith(isFollowed: false));
        showTrToast(context, '已取消关注 ${profile.displayName}。');
      } else {
        await controller.followUser(profile.id);
        if (!mounted) return;
        setState(() => _profile = profile.copyWith(isFollowed: true));
        showTrToast(context, '已关注 ${profile.displayName}。');
      }
    } catch (error) {
      if (mounted) showTrToast(context, errorMessage(error));
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _openPixivProfile() async {
    try {
      final ok = await launchUrl(
        Uri.parse('https://www.pixiv.net/users/${widget.userId}'),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) showTrToast(context, '无法打开系统浏览器。');
    } catch (_) {
      if (mounted) showTrToast(context, '无法打开系统浏览器。');
    }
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
    final profile = _profile;
    final name = profile?.displayName ?? widget.previewName ?? '画师主页';
    final avatarUrl = (profile?.avatarUrl ?? '').isNotEmpty
        ? profile!.avatarUrl
        : (widget.previewAvatarUrl ?? '');
    return Scaffold(
      backgroundColor: ui.canvas,
      appBar: TrAppBar(
        name,
        leading: TrToolButton(
          LucideIcons.arrowLeft,
          '返回',
          () => Navigator.of(context).pop(),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: TrToolButton(
              LucideIcons.externalLink,
              '在 pixiv 查看画师主页',
              _openPixivProfile,
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final baseSide = width < 640 ? 16.0 : (width < 1100 ? 24.0 : 34.0);
          final side = math.max(baseSide, (width - 1320) / 2);
          final minWidth = width < 640 ? 140.0 : 182.0;
          return NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: ArtworkScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 24, side, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TrCard(
                          padding: const EdgeInsets.all(18),
                          child: profile == null && _profileLoading
                              ? const _AuthorProfileSkeleton()
                              : Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        TrAvatar(
                                          name,
                                          size: 72,
                                          image: avatarUrl.isEmpty
                                              ? null
                                              : PixivCacheImage(
                                                  avatarUrl,
                                                  imageService:
                                                      controller.imageService,
                                                ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              TrText(
                                                name,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 22,
                                                  fontWeight: FontWeight.w600,
                                                  color: ui.ink,
                                                  height: 1.3,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              TrText(
                                                profile?.pixivId != null
                                                    ? '@${profile!.pixivId}'
                                                    : 'pixiv #${widget.userId}',
                                                style: ui.caption,
                                              ),
                                              const SizedBox(height: 9),
                                              Wrap(
                                                spacing: 7,
                                                runSpacing: 6,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  if (profile != null) ...[
                                                    TrTag(
                                                      '${profile.followingCount} 关注',
                                                      icon: LucideIcons.users,
                                                    ),
                                                    if (!_worksLoading &&
                                                        _worksError == null)
                                                      TrTag(
                                                        '$_totalWorks 作品',
                                                        icon:
                                                            LucideIcons.images,
                                                      ),
                                                    if (profile.premium)
                                                      const TrTag(
                                                        'Premium',
                                                        icon: LucideIcons
                                                            .sparkles,
                                                      ),
                                                  ] else if (_profileLoading)
                                                    const TrBusy(size: 16),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (profile?.comment.isNotEmpty ==
                                        true) ...[
                                      const SizedBox(height: 14),
                                      TrText(
                                        profile!.comment,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          height: 1.65,
                                          color: ui.ink,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 15),
                                    if (_profileError != null &&
                                        profile == null) ...[
                                      TrNotice(
                                        _profileError!,
                                        tone: TrTone.danger,
                                      ),
                                      const SizedBox(height: 10),
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: TrButton(
                                          '重试读取资料',
                                          style: TrButtonStyle.secondary,
                                          icon: LucideIcons.refreshCw,
                                          onPressed: _refresh,
                                        ),
                                      ),
                                    ] else if (profile == null) ...[
                                      const TrBusy(size: 16),
                                    ] else ...[
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 8,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          TrButton(
                                            key: const ValueKey(
                                              'author-follow-button',
                                            ),
                                            !controller.signedIn
                                                ? '登录后关注'
                                                : profile.isFollowed
                                                ? '已关注'
                                                : '关注',
                                            style: profile.isFollowed
                                                ? TrButtonStyle.secondary
                                                : TrButtonStyle.primary,
                                            icon: !controller.signedIn
                                                ? LucideIcons.logIn
                                                : profile.isFollowed
                                                ? LucideIcons.userCheck
                                                : LucideIcons.userPlus,
                                            loading: _followBusy,
                                            onPressed: profile.isBlocking
                                                ? null
                                                : _toggleFollow,
                                          ),
                                          if (profile.isBlocking)
                                            TrText(
                                              '已屏蔽该画师，无法关注。',
                                              style: ui.caption,
                                            ),
                                          if (_profileLoading)
                                            const TrBusy(size: 16),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                        const SizedBox(height: 22),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TrText(
                                    '作品',
                                    style: ui.heading.copyWith(
                                      fontSize: 22,
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  TrText(
                                    '最新作品在前 · 插画、动图与漫画',
                                    style: ui.caption,
                                  ),
                                ],
                              ),
                            ),
                            TrToolButton(
                              LucideIcons.refreshCw,
                              '刷新画师主页',
                              _worksLoading ? null : _refresh,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
                if (_worksLoading && _works.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 2, side, 12),
                    sliver: SliverToBoxAdapter(
                      child: ArtworkSkeletonGrid(count: 6, minWidth: minWidth),
                    ),
                  )
                else if (_works.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 2, side, 12),
                    sliver: SliverToBoxAdapter(
                      child: SizedBox(
                        height: 280,
                        child: _worksError == null
                            ? TrEmptyView(
                                '还没有公开作品',
                                hint: '这个画师暂时没有可见的插画、动图或漫画作品。',
                                icon: LucideIcons.images,
                                action: TrButton(
                                  '刷新',
                                  style: TrButtonStyle.secondary,
                                  icon: LucideIcons.refreshCw,
                                  onPressed: _refresh,
                                ),
                              )
                            : TrEmptyView(
                                '作品加载失败',
                                hint: _worksError,
                                icon: LucideIcons.circleAlert,
                                action: TrButton(
                                  '重试',
                                  icon: LucideIcons.refreshCw,
                                  onPressed: _refresh,
                                ),
                              ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 0, side, 0),
                    sliver: ArtworkMasonrySliver(
                      items: _works,
                      onOpen: _openArtwork,
                      minWidth: minWidth,
                      maxColumns: 5,
                      cardKeyPrefix: 'author-artwork',
                      enableAuthorLink: false,
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 18, side, 36),
                  sliver: SliverToBoxAdapter(child: _buildFooter()),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFooter() {
    final ui = context.ui;
    if (_loadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: const Center(child: TrBusy(size: 17)),
      );
    }
    if (_worksError != null && _works.isNotEmpty) {
      return TrErrorLine('加载更多失败：$_worksError', retry: _loadMore);
    }
    if (_works.isEmpty) return const SizedBox.shrink();
    if (!_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: TrText(
          '已展示全部 $_totalWorks 件作品。',
          textAlign: TextAlign.center,
          style: ui.caption,
        ),
      );
    }
    return Center(
      child: TextButton(onPressed: _loadMore, child: const TrText('加载更多')),
    );
  }
}

class _AuthorProfileSkeleton extends StatelessWidget {
  const _AuthorProfileSkeleton();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const TrSkeleton(width: 72, height: 72, radius: 36),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                TrSkeleton(width: 150, height: 22),
                SizedBox(height: 9),
                TrSkeleton(width: 105, height: 12),
                SizedBox(height: 14),
                Row(
                  children: [
                    TrSkeleton(width: 72, height: 28, radius: 14),
                    SizedBox(width: 8),
                    TrSkeleton(width: 72, height: 28, radius: 14),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      const TrSkeleton(height: 12),
      const SizedBox(height: 8),
      const FractionallySizedBox(
        widthFactor: .72,
        alignment: Alignment.centerLeft,
        child: TrSkeleton(height: 12),
      ),
      const SizedBox(height: 18),
      const TrSkeleton(height: 46, radius: 23),
    ],
  );
}
