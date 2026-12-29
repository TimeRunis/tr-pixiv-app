import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../app.dart';
import '../../../data/pixiv_cache.dart';
import '../common/viewer_message.dart';
import 'pixiv_network_image.dart';

/// 在真正显示原图首帧之前持续保留缩略图 / 标准图与加载指示，避免切换时黑屏。
class ProgressiveArtworkImage extends StatefulWidget {
  const ProgressiveArtworkImage({
    super.key,
    required this.primaryUrl,
    required this.placeholderUrl,
    required this.thumbnailUrl,
    required this.pageIndex,
  });

  final String primaryUrl;
  final String placeholderUrl;
  final String thumbnailUrl;
  final int pageIndex;

  @override
  State<ProgressiveArtworkImage> createState() =>
      _ProgressiveArtworkImageState();
}

class _ProgressiveArtworkImageState extends State<ProgressiveArtworkImage> {
  bool _ready = false;
  bool _failed = false;

  @override
  void didUpdateWidget(covariant ProgressiveArtworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.primaryUrl != widget.primaryUrl) {
      _ready = false;
      _failed = false;
    }
  }

  void _markReady() {
    if (!mounted || _ready) return;
    setState(() => _ready = true);
  }

  void _markFailed() {
    if (!mounted || _failed) return;
    setState(() => _failed = true);
  }

  @override
  Widget build(BuildContext context) {
    final primary = widget.primaryUrl.trim();
    final placeholder = widget.placeholderUrl.trim();
    final thumbnail = widget.thumbnailUrl.trim();
    final thumbnailKey = ValueKey('artwork-page-thumbnail-${widget.pageIndex}');
    final placeholderKey = ValueKey(
      'artwork-page-placeholder-${widget.pageIndex}',
    );
    final imageKey = ValueKey('artwork-page-image-${widget.pageIndex}');
    if (primary.isEmpty) {
      return const ColoredBox(color: viewerBackground);
    }
    final imageService = AppScope.read(context).imageService;
    final lowRes = thumbnail.isNotEmpty ? thumbnail : placeholder;
    final showThumbnail = !_ready && lowRes.isNotEmpty;
    final showPlaceholder =
        !_ready &&
        placeholder.isNotEmpty &&
        placeholder != primary &&
        placeholder != lowRes;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (showThumbnail)
          Opacity(
            opacity: 0.55,
            child: PixivNetworkImage(
              lowRes,
              key: lowRes == thumbnail ? thumbnailKey : placeholderKey,
              fit: BoxFit.contain,
            ),
          ),
        if (showPlaceholder)
          PixivNetworkImage(
            placeholder,
            key: placeholderKey,
            fit: BoxFit.contain,
          ),
        Image(
          key: imageKey,
          image: PixivCacheImage(primary, imageService: imageService),
          fit: BoxFit.contain,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            final ready = wasSynchronouslyLoaded || frame != null;
            if (ready) {
              WidgetsBinding.instance.addPostFrameCallback((_) => _markReady());
            }
            return Opacity(opacity: ready ? 1 : 0, child: child);
          },
          errorBuilder: (context, error, stackTrace) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _markFailed());
            return const SizedBox.shrink();
          },
        ),
        if (!_ready && !_failed)
          Center(
            child: SizedBox(
              key: ValueKey('artwork-page-loading-${widget.pageIndex}'),
              width: context.trAdaptive.componentSize(22),
              height: context.trAdaptive.componentSize(22),
              child: const TrBusy(size: 22),
            ),
          ),
      ],
    );
  }
}
