import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/controllers/artwork_viewer_controller.dart';
import '../../../data/models.dart';
import '../../../data/ugoira_codec.dart';
import '../common/dark_icon_button.dart';
import '../common/dark_pill.dart';
import '../common/viewer_message.dart';
import '../common/zoomable_media.dart';
import 'image_context_menu.dart';
import 'pixiv_network_image.dart';
import 'progressive_artwork_image.dart';
import 'ugoira_stage.dart';
import 'viewer_controls.dart';

/// 作品画面舞台：按加载状态分发预览占位、错误重试、动图舞台或多页图片，
/// 并承载手势、右键菜单与画面控件。交互状态全部来自 [viewer]。
class ArtworkViewerStage extends StatelessWidget {
  const ArtworkViewerStage({
    super.key,
    required this.viewer,
    required this.detail,
    required this.preview,
    required this.pages,
    required this.loading,
    required this.mediaLoading,
    required this.mediaError,
    required this.originalQuality,
    required this.cachedOriginalPageIndexes,
    required this.cachedRegularPageIndexes,
    required this.imageBusy,
    required this.onRetryMedia,
    required this.onToggleQuality,
    required this.onCopy,
    required this.onSave,
    required this.onShare,
    required this.onContextMenu,
    required this.onToggleFullScreen,
    required this.meta,
    required this.ugoira,
    required this.ugoiraLoading,
    required this.ugoiraError,
    required this.downloadProgress,
    required this.onRetryUgoira,
    required this.onExport,
  });

  final ArtworkViewerController viewer;
  final ArtworkDetail? detail;
  final Artwork? preview;
  final List<ArtworkPageImage> pages;
  final bool loading;
  final bool mediaLoading;
  final String? mediaError;
  final bool originalQuality;
  final Set<int> cachedOriginalPageIndexes;
  final Set<int> cachedRegularPageIndexes;
  final bool imageBusy;
  final VoidCallback onRetryMedia;
  final VoidCallback onToggleQuality;
  final VoidCallback onCopy;
  final VoidCallback onSave;
  final VoidCallback onShare;
  final ValueChanged<Offset> onContextMenu;
  final VoidCallback onToggleFullScreen;
  final UgoiraMeta? meta;
  final UgoiraPackage? ugoira;
  final bool ugoiraLoading;
  final String? ugoiraError;
  final double? downloadProgress;
  final VoidCallback? onRetryUgoira;
  final VoidCallback? onExport;

  bool get _isMobile =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  bool _pageHasQualityChoice(int index) {
    if (index < 0 || index >= pages.length) return false;
    final page = pages[index];
    final original = page.original.trim();
    final regular = page.regular.trim();
    return original.isNotEmpty && regular.isNotEmpty && original != regular;
  }

  bool _useOriginalForPage(int index) {
    if (!_pageHasQualityChoice(index)) return originalQuality;
    if (cachedOriginalPageIndexes.contains(index)) return true;
    if (cachedRegularPageIndexes.contains(index)) return false;
    return originalQuality;
  }

  @override
  Widget build(BuildContext context) {
    final detail = this.detail;
    final adaptive = context.trAdaptive;
    if (loading || detail == null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          if (preview?.thumbnailUrl.isNotEmpty ?? false)
            Hero(
              tag: preview!,
              child: Opacity(
                opacity: 0.45,
                child: PixivNetworkImage(
                  preview!.thumbnailUrl,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          const Center(child: TrBusy(size: 22)),
        ],
      );
    }
    if (mediaLoading) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Hero(
            tag: preview ?? detail.artwork,
            child: Opacity(
              opacity: 0.5,
              child: PixivNetworkImage(
                detail.regularUrl,
                placeholderUrl: preview?.thumbnailUrl,
                fit: BoxFit.contain,
              ),
            ),
          ),
          const Center(child: TrBusy(size: 22)),
        ],
      );
    }
    if (mediaError != null) {
      return ViewerMessage(
        icon: LucideIcons.circleAlert,
        title: '画作页面加载失败',
        detail: mediaError!,
        action: TrButton(
          '重试',
          icon: LucideIcons.refreshCw,
          onPressed: onRetryMedia,
        ),
      );
    }
    if (detail.artwork.isUgoira) {
      return UgoiraStage(
        viewer: viewer,
        meta: meta,
        package: ugoira,
        previewUrl: meta?.previewUrl.isNotEmpty == true
            ? meta!.previewUrl
            : detail.regularUrl,
        loading: ugoiraLoading,
        error: ugoiraError,
        downloadProgress: downloadProgress,
        onRetry: onRetryUgoira,
        onExport: onExport,
        onToggleFullScreen: onToggleFullScreen,
      );
    }
    if (pages.isEmpty) {
      return ViewerMessage(
        icon: LucideIcons.imageOff,
        title: '这个作品没有可显示的页面',
        detail: '可以到 pixiv 查看作品原页。',
        action: TrButton(
          '重试',
          icon: LucideIcons.refreshCw,
          onPressed: onRetryMedia,
        ),
      );
    }

    final previewThumbnail = preview?.thumbnailUrl.trim() ?? '';
    final firstPageThumbnail = previewThumbnail.isNotEmpty
        ? previewThumbnail
        : detail.regularUrl;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '画作画面，轻点显示或隐藏图片控件',
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 菜单锚点和手势层铺满同一个 Stack，共用画面内的局部坐标。
          ImageContextMenu(
            controller: viewer.imageContextMenuController,
            isMobile: _isMobile,
            onCopy: onCopy,
            onSave: onSave,
            onShare: onShare,
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: viewer.toggleImageControls,
            onSecondaryTapDown: (details) =>
                onContextMenu(details.localPosition),
            onLongPressStart: (details) => onContextMenu(details.localPosition),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: viewer.onPointerDown,
              onPointerMove: viewer.onPointerMove,
              onPointerUp: viewer.onPointerUp,
              onPointerCancel: viewer.onPointerCancel,
              child: PageView.builder(
                key: const PageStorageKey('artwork-pages'),
                controller: viewer.pageController,
                itemCount: pages.length,
                allowImplicitScrolling: true,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: viewer.onPageChanged,
                itemBuilder: (context, index) {
                  final page = pages[index];
                  final original = _useOriginalForPage(index);
                  return ZoomableMedia(
                    key: ValueKey(
                      'page-$index-${original ? 'original' : 'regular'}',
                    ),
                    active: index == viewer.pageIndex,
                    fullScreen: viewer.fullScreen,
                    onZoomChanged: (zoomed) =>
                        viewer.onPageZoomChanged(index, zoomed),
                    child: ProgressiveArtworkImage(
                      primaryUrl: original ? page.original : page.regular,
                      placeholderUrl: page.regular.isNotEmpty
                          ? page.regular
                          : index == 0
                          ? detail.regularUrl
                          : '',
                      thumbnailUrl: index == 0 ? firstPageThumbnail : '',
                      pageIndex: index,
                    ),
                  );
                },
              ),
            ),
          ),
          if (viewer.imageControlsVisible) ...[
            Positioned(
              top: 12,
              right: 12,
              child: DarkPill(
                key: const ValueKey('image-actions'),
                child: imageBusy
                    ? Padding(
                        padding: EdgeInsets.all(adaptive.space(8)),
                        child: TrBusy(size: 16),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DarkIconButton(
                            icon: LucideIcons.share2,
                            tooltip: '转发图片…',
                            onTap: onShare,
                          ),
                          if (!_isMobile)
                            DarkIconButton(
                              icon: LucideIcons.copy,
                              tooltip: '复制图片',
                              onTap: onCopy,
                            ),
                          DarkIconButton(
                            icon: LucideIcons.download,
                            tooltip: '保存图片…',
                            onTap: onSave,
                          ),
                        ],
                      ),
              ),
            ),
            ViewerControls(
              fullScreen: viewer.fullScreen,
              onToggleFullScreen: onToggleFullScreen,
              leading:
                  _pageHasQualityChoice(viewer.pageIndex) &&
                      !cachedOriginalPageIndexes.contains(viewer.pageIndex)
                  ? DarkPill(
                      key: const ValueKey('image-controls'),
                      child: DarkIconButton(
                        icon: originalQuality
                            ? LucideIcons.scan
                            : LucideIcons.image,
                        tooltip: originalQuality
                            ? '当前为原图，点击切换为 1200px 标准图'
                            : '当前为标准图，点击加载原图',
                        onTap: onToggleQuality,
                        trailingLabel: originalQuality ? '原图' : '标准',
                      ),
                    )
                  : null,
              center: pages.length > 1
                  ? DarkPill(
                      key: const ValueKey('image-page-controls'),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DarkIconButton(
                            icon: LucideIcons.chevronLeft,
                            tooltip: '上一页',
                            onTap: viewer.pageIndex > 0
                                ? () => viewer.goToPage(viewer.pageIndex - 1)
                                : null,
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: adaptive.space(8),
                            ),
                            child: TrText(
                              '${viewer.pageIndex + 1} / ${pages.length}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          DarkIconButton(
                            icon: LucideIcons.chevronRight,
                            tooltip: '下一页',
                            onTap: viewer.pageIndex < pages.length - 1
                                ? () => viewer.goToPage(viewer.pageIndex + 1)
                                : null,
                          ),
                        ],
                      ),
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}
