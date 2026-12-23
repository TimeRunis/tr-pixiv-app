import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../app.dart';
import '../core/formatters.dart';
import '../data/models.dart';
import '../data/pixiv_cache.dart';
import 'author_page.dart';

/// 组合框架滚动列表和回到顶部操作的作品列表容器。
///
/// 控制器由这里统一持有，保证 [TrBackToTop] 与 [CustomScrollView]
/// 使用同一个滚动位置。
class ArtworkScrollView extends StatefulWidget {
  const ArtworkScrollView({super.key, required this.slivers});

  final List<Widget> slivers;

  @override
  State<ArtworkScrollView> createState() => _ArtworkScrollViewState();
}

class _ArtworkScrollViewState extends State<ArtworkScrollView> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final isNarrow = MediaQuery.sizeOf(context).width < 640;
    return TrBackToTop(
      controller: _controller,
      alignment: Alignment.bottomRight,
      padding: EdgeInsets.only(
        right: 16,
        bottom: isNarrow ? bottomInset + 16 : 16,
      ),
      child: TrFastScrollView(controller: _controller, slivers: widget.slivers),
    );
  }
}

/// 带 pixiv Referer 的网络图片，支持低清占位与淡入。
class PixivNetworkImage extends StatelessWidget {
  const PixivNetworkImage(
    this.url, {
    super.key,
    this.placeholderUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.cacheWidth,
    this.alignment = Alignment.center,
  });

  final String url;
  final String? placeholderUrl;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int? cacheWidth;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final primary = url.trim();
    final placeholder = placeholderUrl?.trim() ?? '';
    final hasPlaceholder = placeholder.isNotEmpty && placeholder != primary;
    if (primary.isEmpty && !hasPlaceholder) {
      return const _ImageFallback();
    }
    final imageService = AppScope.read(context).imageService;

    Widget networkImage(String source, {required bool isPlaceholder}) {
      final provider = PixivCacheImage(source, imageService: imageService);
      return Image(
        image: !isPlaceholder && cacheWidth != null
            ? ResizeImage(provider, width: cacheWidth)
            : provider,
        fit: fit,
        width: width,
        height: height,
        alignment: alignment,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (isPlaceholder) return child;
          return AnimatedOpacity(
            opacity: wasSynchronouslyLoaded || frame != null ? 1 : 0,
            duration: context.feedbackTime,
            curve: Curves.easeOut,
            child: child,
          );
        },
        errorBuilder: (_, _, _) =>
            isPlaceholder ? const _ImageFallback() : const SizedBox.shrink(),
      );
    }

    if (hasPlaceholder) {
      return Stack(
        fit: StackFit.expand,
        children: [
          networkImage(placeholder, isPlaceholder: true),
          if (primary.isNotEmpty) networkImage(primary, isPlaceholder: false),
        ],
      );
    }
    return networkImage(primary, isPlaceholder: false);
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.ui.soft,
    child: Center(
      child: Icon(LucideIcons.imageOff, size: 26, color: context.ui.muted),
    ),
  );
}

/// 与封面使用同一个卡片实例，避免同一画师的多张卡片共用 Hero 标签。
class ArtworkHero extends StatelessWidget {
  const ArtworkHero.title(this.artwork, {super.key, required this.child})
    : _part = 'title';
  const ArtworkHero.avatar(this.artwork, {super.key, required this.child})
    : _part = 'avatar';
  const ArtworkHero.name(this.artwork, {super.key, required this.child})
    : _part = 'name';

  final Artwork artwork;
  final String _part;
  final Widget child;

  @override
  Widget build(BuildContext context) => Hero(
    tag: (artwork, _part),
    child: DefaultTextStyle(
      style: DefaultTextStyle.of(context).style,
      child: child,
    ),
  );
}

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
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: const Color(0xa60f1115),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.32),
                                ),
                              ),
                              child: const Icon(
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
              12,
              compact ? 9 : 11,
              12,
              compact ? 10 : 12,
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
                const SizedBox(height: 8),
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
                            Icon(
                              showBookmarks
                                  ? LucideIcons.bookmark
                                  : LucideIcons.eye,
                              size: 12,
                              color: ui.muted,
                            ),
                            const SizedBox(width: 3),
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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: foreground),
              const SizedBox(width: 4),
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

/// 作品瀑布流。它直接作为 sliver 放进页面的 [CustomScrollView]，复用框架
/// [TrMasonrySliver] 的列宽计算与重排动画；卡片高度由作品画幅决定。
class ArtworkMasonrySliver extends StatelessWidget {
  const ArtworkMasonrySliver({
    super.key,
    required this.items,
    required this.onOpen,
    this.minWidth = 188,
    this.maxColumns = 5,
    this.gap = 16,
    this.cardKeyPrefix = 'artwork',
    this.enableAuthorLink = true,
  });

  final List<Artwork> items;
  final ValueChanged<Artwork> onOpen;
  final double minWidth;
  final double gap;
  final int maxColumns;
  final String cardKeyPrefix;
  final bool enableAuthorLink;

  @override
  Widget build(BuildContext context) => TrMasonrySliver(
    itemCount: items.length,
    minWidth: minWidth,
    maxColumns: maxColumns,
    gap: gap,
    animation: TrMasonryAnimation.reflow,
    itemBuilder: (context, index) {
      final artwork = items[index];
      return ArtworkCard(
        key: ValueKey('$cardKeyPrefix-${artwork.id}'),
        artwork: artwork,
        onTap: () => onOpen(artwork),
        enableAuthorLink: enableAuthorLink,
      );
    },
  );
}

class ArtworkSkeletonGrid extends StatelessWidget {
  const ArtworkSkeletonGrid({
    super.key,
    this.count = 8,
    this.minWidth = 188,
    this.maxColumns = 5,
  });

  final int count;
  final double minWidth;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return TrGrid(
      minWidth: minWidth,
      maxColumns: maxColumns,
      gap: 16,
      children: [
        for (var i = 0; i < count; i++)
          TrCard(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 4 / 5,
                  child: ColoredBox(color: ui.soft),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const TrSkeleton(height: 13),
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          const TrSkeleton(width: 18, height: 18, radius: 9),
                          const SizedBox(width: 6),
                          const Expanded(child: TrSkeleton(height: 10)),
                          const SizedBox(width: 18),
                          const TrSkeleton(width: 32, height: 10),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: context.selectionTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: context.accent),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TrText(
                title,
                style: TextStyle(
                  color: ui.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                TrText(subtitle!, style: ui.caption),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    );
  }
}

class TagPill extends StatelessWidget {
  const TagPill({
    super.key,
    required this.label,
    this.icon,
    this.tooltip,
    this.onTap,
    this.onRemove,
    this.selected = false,
    this.dense = false,
    this.trailingLabel,
    this.enabled = true,
  });

  final String label;
  final IconData? icon;
  final String? tooltip;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final bool selected;
  final bool dense;
  final String? trailingLabel;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final interactive = enabled && (onTap != null || onRemove != null);
    final shape = StadiumBorder(
      side: BorderSide(
        color: selected ? context.accent.withValues(alpha: 0.55) : ui.line,
      ),
    );
    Widget content = Material(
      color: !enabled
          ? ui.soft.withValues(alpha: 0.45)
          : (selected ? context.selectionTint : ui.soft),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: shape,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: dense ? 10 : 12,
            vertical: dense ? 6 : 8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: dense ? 13 : 14,
                  color: !enabled
                      ? ui.muted.withValues(alpha: 0.45)
                      : (selected ? context.accent : ui.muted),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: TrText(
                  label,
                  overflow: TextOverflow.ellipsis,
                  color: enabled ? null : ui.muted,
                  style: TextStyle(
                    fontSize: dense ? 12.5 : 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (trailingLabel != null) ...[
                const SizedBox(width: 6),
                TrText(
                  trailingLabel!,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: dense ? 11.5 : 12,
                    color: enabled
                        ? ui.muted
                        : ui.muted.withValues(alpha: 0.55),
                  ),
                ),
              ],
              if (onRemove != null) ...[
                const SizedBox(width: 5),
                InkWell(
                  onTap: onRemove,
                  customBorder: const CircleBorder(),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(LucideIcons.x, size: 13, color: ui.muted),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!interactive) content = ExcludeSemantics(child: content);
    if (tooltip != null && tooltip!.isNotEmpty) {
      content = TrTooltip(tooltip!, child: content);
    }
    return content;
  }
}

/// 用于长内容标题与说明的统一最大宽度容器。
class ContentFrame extends StatelessWidget {
  const ContentFrame({
    super.key,
    required this.child,
    this.maxWidth = 1320,
    this.padding = const EdgeInsets.fromLTRB(24, 24, 24, 32),
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Padding(padding: padding, child: child),
    ),
  );
}
