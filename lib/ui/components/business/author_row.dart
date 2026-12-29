import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../app.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models.dart';
import '../../../data/pixiv_cache.dart';
import '../../pages/author_page.dart';
import 'artwork_hero.dart';

/// 作品信息面板的画师行：头像、画师名与作品日期，右侧为关注按钮。
class AuthorRow extends StatelessWidget {
  const AuthorRow({
    super.key,
    required this.artwork,
    required this.preview,
    required this.authorProfile,
    required this.authorProfileLoading,
    required this.authorFollowBusy,
    required this.signedIn,
    required this.detailLoaded,
    required this.onToggleFollow,
    required this.onRetryProfile,
  });

  final Artwork artwork;
  final Artwork? preview;
  final UserProfile? authorProfile;
  final bool authorProfileLoading;
  final bool authorFollowBusy;
  final bool signedIn;
  final bool detailLoaded;
  final ValueChanged<String> onToggleFollow;
  final ValueChanged<String> onRetryProfile;

  Widget _followButton(BuildContext context, String authorId) {
    final adaptive = context.trAdaptive;
    if (authorProfileLoading) {
      return SizedBox(
        width: adaptive.componentSize(74),
        height: adaptive.componentSize(36),
        child: Center(child: TrBusy(size: 16)),
      );
    }
    if (authorProfile == null) {
      return TrButton(
        '重试',
        style: TrButtonStyle.secondary,
        icon: LucideIcons.refreshCw,
        loading: authorFollowBusy,
        onPressed: authorFollowBusy ? null : () => onRetryProfile(authorId),
      );
    }
    final profile = authorProfile!;
    final isFollowed = profile.isFollowed;
    return TrButton(
      !signedIn
          ? '登录后关注'
          : isFollowed
          ? '已关注'
          : '关注',
      style: isFollowed ? TrButtonStyle.secondary : TrButtonStyle.primary,
      icon: !signedIn
          ? LucideIcons.logIn
          : isFollowed
          ? LucideIcons.userCheck
          : LucideIcons.userPlus,
      loading: authorFollowBusy,
      onPressed: authorFollowBusy || profile.isBlocking
          ? null
          : () => onToggleFollow(authorId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final source = preview ?? artwork;
    final sameAuthor = preview?.authorId == artwork.authorId;
    final avatarUrl = [
      authorProfile?.avatarUrl,
      artwork.authorAvatarUrl,
      if (sameAuthor) preview?.authorAvatarUrl,
    ].whereType<String>().where((url) => url.isNotEmpty).firstOrNull;
    final name =
        [
          artwork.authorName,
          authorProfile?.name,
          if (sameAuthor) preview?.authorName,
        ].whereType<String>().where((name) => name.isNotEmpty).firstOrNull ??
        '未知画师';
    final author = TrRow(
      key: const ValueKey('artwork-author-link'),
      backgroundColor: Colors.transparent,
      onTap: artwork.authorId.isEmpty
          ? null
          : () => openAuthorPage(
              context,
              authorId: artwork.authorId,
              authorName: name,
              authorAvatarUrl: avatarUrl,
            ),
      leading: ArtworkHero.avatar(
        source,
        child: TrAvatar(
          name,
          size: 42,
          image: avatarUrl == null
              ? null
              : PixivCacheImage(
                  avatarUrl,
                  imageService: AppScope.read(context).imageService,
                ),
        ),
      ),
      title: ArtworkHero.name(
        source,
        child: TrText(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: ui.ink,
          ),
        ),
      ),
      subtitle: TrText(
        [
          if (artwork.createDate != null) formatDate(artwork.createDate),
          'pixiv #${artwork.id}',
        ].join(' · '),
        style: ui.caption,
      ),
      trailing: artwork.authorId.isEmpty
          ? null
          : const TrIcon(LucideIcons.chevronRight),
    );
    if (artwork.authorId.isEmpty) return author;
    final follow = !detailLoaded
        ? const TrSkeleton(width: 74, height: 36)
        : _followButton(context, artwork.authorId);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 320 ||
            MediaQuery.textScalerOf(context).scale(15) > 18) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              author,
              SizedBox(height: adaptive.space(8)),
              follow,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: author),
            SizedBox(width: adaptive.space(8)),
            follow,
          ],
        );
      },
    );
  }
}
