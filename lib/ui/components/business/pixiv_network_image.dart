import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../app.dart';
import '../../../data/pixiv_cache.dart';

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
      child: TrIcon(LucideIcons.imageOff, size: 26, color: context.ui.muted),
    ),
  );
}
