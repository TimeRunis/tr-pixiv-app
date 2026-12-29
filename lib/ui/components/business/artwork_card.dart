import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../app.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models.dart';
import '../../../data/pixiv_cache.dart';
import '../../pages/author_page.dart';
import 'artwork_hero.dart';
import 'pixiv_network_image.dart';

class ArtworkCard extends StatelessWidget {
  const ArtworkCard({
    super.key,
    required this.artwork,
    required this.onTap,
    this.compact = false,
    this.enableAuthorLink = true,
  });

  final Artwork artwork;
  final VoidCallback onTap;
  final bool compact;
  final bool enableAuthorLink;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final avatarUrl = artwork.authorAvatarUrl;
    final showBookmarks = artwork.bookmarkCount > 0;
    final cardMetric = showBookmarks
        ? artwork.bookmarkCount
        : artwork.viewCount;
    final rawAspect = artwork.width > 0 && artwork.height > 0
        ? artwork.width / artwork.height
        : 0.8;
    final imageAspect = rawAspect.clamp(0.68, 1.25).toDouble();
    final authorTap = enableAuthorLink && artwork.authorId.isNotEmpty
        ? () => openAuthorPage(
            context,
            authorId: artwork.authorId,
            authorName: artwork.authorName,
            authorAvatarUrl: artwork.authorAvatarUrl,
          )
        : null;
    return TrCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: imageAspect,
            child: ColoredBox(
              color: ui.soft,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: artwork,
                    child: PixivNetworkImage(
                      artwork.thumbnailUrl,
                      cacheWidth: 560,
                      fit: BoxFit.cover,
                    ),
                  ),
                  if (artwork.isUgoira)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Center(
                          child: Semantics(
                            label: '动图，点击查看播放',
                            child: Container(
                              key: ValueKey('ugoira-play-${artwork.id}'),
                              width: adaptive.componentSize(42),
                              height: adaptive.componentSize(42),
                              decoration: BoxDecoration(
                                color: const Color(0xa60f1115),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.32),
                                ),
                              ),
                              child: const TrIcon(
                                LucideIcons.play,
                                size: 21,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 8,
                    top: 8,
                    right: 8,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!artwork.isUgoira && artwork.pageCount > 1)
                          _ImageBadge(
                            icon: LucideIcons.images,
                            label: '${artwork.pageCount}',
                          )
                        else
                          const SizedBox.shrink(),
                        if (artwork.xRestrict > 0)
                          const _ImageBadge(label: 'R-18', warning: true)
                        else
                          const SizedBox.shrink(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              adaptive.space(12),
              adaptive.space(compact ? 9 : 11),
              adaptive.space(12),
              adaptive.space(compact ? 10 : 12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ArtworkHero.title(
                  artwork,
                  child: TrText(
                    artwork.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ui.ink,
                      fontSize: compact ? 13 : 14,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
                SizedBox(height: adaptive.space(8)),
                TrRow(
                  key: ValueKey('artwork-author-${artwork.id}'),
                  onTap: authorTap,
                  enabled: authorTap != null,
                  minHeight: 0,
                  spacing: 6,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  backgroundColor: Colors.transparent,
                  title: ArtworkHero.name(
                    artwork,
                    child: TrText(
                      artwork.displayAuthor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: ui.muted),
                    ),
                  ),
                  leading: ArtworkHero.avatar(
                    artwork,
                    child: TrAvatar(
                      artwork.displayAuthor,
                      size: 18,
                      image: avatarUrl.isEmpty
                          ? null
                          : PixivCacheImage(
                              avatarUrl,
                              imageService: AppScope.read(context).imageService,
                            ),
                    ),
                  ),
                  trailing: cardMetric > 0
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TrIcon(
                              showBookmarks
                                  ? LucideIcons.bookmark
                                  : LucideIcons.eye,
                              size: 12,
                              color: ui.muted,
                            ),
                            SizedBox(width: adaptive.space(3)),
                            TrText(
                              formatCount(cardMetric),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: ui.muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        )
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageBadge extends StatelessWidget {
  const _ImageBadge({this.icon, required this.label, this.warning = false});

  final IconData? icon;
  final String label;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final background = warning
        ? const Color(0xddb3261e)
        : const Color(0xcc16181d);
    final foreground = readableOn(background);
    final adaptive = context.trAdaptive;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: adaptive.space(8),
          vertical: adaptive.space(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              TrIcon(icon, size: 12, color: foreground),
              SizedBox(width: adaptive.space(4)),
            ],
            TrText(
              label,
              background: background,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
