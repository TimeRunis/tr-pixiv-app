import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/controllers/artwork_viewer_controller.dart';
import '../../../data/models.dart';
import 'pixiv_network_image.dart';

/// 信息面板里的多图预览条：横向缩略图，点击跳页，支持鼠标横向滚动。
class PagePreviewStrip extends StatelessWidget {
  const PagePreviewStrip({
    super.key,
    required this.viewer,
    required this.pages,
  });

  final ArtworkViewerController viewer;
  final List<ArtworkPageImage> pages;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TrText(
                '多图预览',
                style: TextStyle(
                  color: ui.ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (pages.isNotEmpty)
              TrText(
                '${viewer.pageIndex + 1} / ${viewer.pageCount}',
                style: ui.caption,
              ),
          ],
        ),
        SizedBox(height: adaptive.space(9)),
        if (pages.isEmpty)
          const TrSkeleton(height: 82)
        else
          Listener(
            key: const PageStorageKey('artwork-thumbnails'),
            onPointerSignal: viewer.handlePreviewPointerSignal,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  ...ScrollConfiguration.of(context).dragDevices,
                  PointerDeviceKind.mouse,
                },
              ),
              child: SizedBox(
                height: adaptive.componentSize(82),
                child: ListView.separated(
                  key: const ValueKey('artwork-page-previews'),
                  controller: viewer.pagePreviewScrollController,
                  scrollDirection: Axis.horizontal,
                  itemCount: pages.length,
                  separatorBuilder: (_, _) =>
                      SizedBox(width: adaptive.space(8)),
                  itemBuilder: (context, index) {
                    final page = pages[index];
                    final selected = index == viewer.pageIndex;
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: '第 ${index + 1} 页预览',
                      child: GestureDetector(
                        key: ValueKey('artwork-page-preview-$index'),
                        onTap: () => viewer.goToPage(index),
                        child: AnimatedContainer(
                          duration: context.feedbackTime,
                          width: adaptive.componentSize(62),
                          padding: EdgeInsets.all(adaptive.space(2)),
                          decoration: BoxDecoration(
                            color: selected ? context.accent : ui.soft,
                            borderRadius: BorderRadius.circular(
                              adaptive.componentSize(10),
                            ),
                            border: Border.all(
                              color: selected ? context.accent : ui.line,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              adaptive.componentSize(7),
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                PixivNetworkImage(
                                  page.thumbnail,
                                  fit: BoxFit.cover,
                                ),
                                Align(
                                  alignment: Alignment.bottomRight,
                                  child: Container(
                                    margin: EdgeInsets.all(adaptive.space(3)),
                                    padding: EdgeInsets.symmetric(
                                      horizontal: adaptive.space(4),
                                      vertical: adaptive.space(1),
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.68,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        adaptive.componentSize(4),
                                      ),
                                    ),
                                    child: TrText(
                                      '${index + 1}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}
