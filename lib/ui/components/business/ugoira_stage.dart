import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/controllers/artwork_viewer_controller.dart';
import '../../../data/models.dart';
import '../../../data/ugoira_codec.dart';
import '../common/dark_icon_button.dart';
import '../common/dark_pill.dart';
import '../common/viewer_message.dart';
import '../common/zoomable_media.dart';
import 'pixiv_network_image.dart';
import 'viewer_controls.dart';

/// 动图舞台：流式加载进度、错误重试，以及帧画面与播放控件。
class UgoiraStage extends StatelessWidget {
  const UgoiraStage({
    super.key,
    required this.viewer,
    required this.meta,
    required this.package,
    required this.previewUrl,
    required this.loading,
    required this.error,
    required this.downloadProgress,
    required this.onRetry,
    required this.onExport,
    required this.onToggleFullScreen,
  });

  final ArtworkViewerController viewer;
  final UgoiraMeta? meta;
  final UgoiraPackage? package;
  final String previewUrl;
  final bool loading;
  final String? error;
  final double? downloadProgress;
  final VoidCallback? onRetry;
  final VoidCallback? onExport;
  final VoidCallback onToggleFullScreen;

  @override
  Widget build(BuildContext context) {
    final adaptive = context.trAdaptive;
    if (loading && package == null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: 0.38,
            child: PixivNetworkImage(previewUrl, fit: BoxFit.contain),
          ),
          Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: adaptive.space(42)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const TrBusy(size: 22),
                  SizedBox(height: adaptive.space(14)),
                  SizedBox(
                    width: adaptive.componentSize(230),
                    child: TrProgress(value: downloadProgress),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (error != null || package == null || meta == null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: 0.32,
            child: PixivNetworkImage(previewUrl, fit: BoxFit.contain),
          ),
          ViewerMessage(
            icon: LucideIcons.circleAlert,
            title: '动图加载失败',
            detail: error ?? '没有读取到动图帧。',
            action: TrButton(
              '重新加载动图',
              icon: LucideIcons.refreshCw,
              onPressed: onRetry,
            ),
          ),
        ],
      );
    }

    final currentPackage = package!;
    final frameIndex = viewer.frameIndex;
    final frame = currentPackage
        .frames[frameIndex.clamp(0, currentPackage.frames.length - 1)];
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '动图画面，轻点显示或隐藏播放控件',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: viewer.toggleUgoiraControls,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ZoomableMedia(
              fullScreen: viewer.fullScreen,
              child: Center(
                // 逐帧播放用裸 Image.memory：TrImage 的 frameBuilder 在每次
                // 换 provider 时切到占位分支并交叉淡化，高帧率下持续闪烁；
                // gaplessPlayback 保留旧帧直到新帧解码完成。
                child: Image.memory(
                  key: const ValueKey('ugoira-frame'),
                  frame.bytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                  semanticLabel: 'Ugoira 第 ${frameIndex + 1} 帧',
                  errorBuilder: (_, _, _) => const ViewerMessage(
                    icon: LucideIcons.imageOff,
                    title: '无法显示这一帧',
                    detail: '请重试加载动图。',
                  ),
                ),
              ),
            ),
            if (viewer.ugoiraControlsVisible)
              ViewerControls(
                fullScreen: viewer.fullScreen,
                onToggleFullScreen: onToggleFullScreen,
                center: DarkPill(
                  key: const ValueKey('ugoira-controls'),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DarkIconButton(
                        icon: viewer.playing
                            ? LucideIcons.pause
                            : LucideIcons.play,
                        tooltip: viewer.playing ? '暂停动图' : '播放动图',
                        onTap: viewer.togglePlay,
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: adaptive.space(8),
                        ),
                        child: TrText(
                          '${frameIndex + 1} / ${currentPackage.frameCount}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      SizedBox(width: adaptive.space(2)),
                      Container(
                        width: 1,
                        height: adaptive.componentSize(16),
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                      SizedBox(width: adaptive.space(4)),
                      DarkIconButton(
                        tooltip: '切换播放速度',
                        onTap: viewer.cycleSpeed,
                        trailingLabel: viewer.speedLabel,
                      ),
                      DarkIconButton(
                        icon: LucideIcons.download,
                        tooltip: '导出或转发此动图',
                        onTap: onExport,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
