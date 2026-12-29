import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/utils/formatters.dart';
import '../../../data/models.dart';
import '../../../data/ugoira_codec.dart';
import '../common/expandable_caption.dart';
import '../common/info_skeleton.dart';
import '../common/metric.dart';
import '../common/tag_pill.dart';

/// 作品信息面板的主体：喜欢/收藏、数据统计、动图摘要、标签、简介与外链。
/// 预览条、画师行与标题由页面组合在其上方。
class ArtworkInfoPanel extends StatelessWidget {
  const ArtworkInfoPanel({
    super.key,
    required this.preview,
    required this.detail,
    required this.isLiked,
    required this.likeCount,
    required this.likeBusy,
    required this.isBookmarked,
    required this.bookmarkCount,
    required this.bookmarkBusy,
    required this.ugoira,
    required this.ugoiraLoading,
    required this.ugoiraComplete,
    required this.ugoiraFromCache,
    required this.ugoiraTotalFrames,
    required this.onToggleLike,
    required this.onToggleBookmark,
    required this.onOpenExport,
    required this.onOpenTagSearch,
    required this.onOpenPixiv,
  });

  /// 仅用于骨架屏判断（detail 为空时以预览卡数据决定表头占位）。
  final Artwork? preview;
  final ArtworkDetail? detail;
  final bool isLiked;
  final int likeCount;
  final bool likeBusy;
  final bool isBookmarked;
  final int bookmarkCount;
  final bool bookmarkBusy;
  final UgoiraPackage? ugoira;
  final bool ugoiraLoading;
  final bool ugoiraComplete;
  final bool ugoiraFromCache;
  final int? ugoiraTotalFrames;
  final VoidCallback onToggleLike;
  final VoidCallback onToggleBookmark;
  final VoidCallback onOpenExport;
  final ValueChanged<String> onOpenTagSearch;
  final VoidCallback onOpenPixiv;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final detail = this.detail;
    if (detail == null) {
      return InfoSkeleton(showHeader: preview == null);
    }
    final artwork = detail.artwork;
    final currentPackage = ugoira;
    return TrColumn(
      padding: EdgeInsets.zero,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        if (detail.seriesTitle != null)
          Padding(
            padding: EdgeInsets.only(top: adaptive.space(6)),
            child: TrText('系列 · ${detail.seriesTitle}', style: ui.caption),
          ),
        Padding(
          padding: EdgeInsets.only(
            top: adaptive.space(detail.seriesTitle != null ? 10 : 14),
          ),
          child: Row(
            children: [
              Expanded(
                child: TrButton(
                  key: const ValueKey('artwork-like-button'),
                  isLiked ? '已喜欢 $likeCount' : '喜欢 $likeCount',
                  style: isLiked
                      ? TrButtonStyle.secondary
                      : TrButtonStyle.primary,
                  icon: isLiked ? Icons.favorite : Icons.favorite_border,
                  loading: likeBusy,
                  onPressed: likeBusy ? null : onToggleLike,
                ),
              ),
              SizedBox(width: adaptive.space(10)),
              Expanded(
                child: TrButton(
                  key: const ValueKey('artwork-bookmark-button'),
                  isBookmarked ? '已收藏 $bookmarkCount' : '收藏 $bookmarkCount',
                  style: isBookmarked
                      ? TrButtonStyle.secondary
                      : TrButtonStyle.primary,
                  icon: isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                  loading: bookmarkBusy,
                  onPressed: bookmarkBusy ? null : onToggleBookmark,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(14)),
          child: Row(
            children: [
              Expanded(
                child: Metric(
                  icon: LucideIcons.eye,
                  value: formatCount(artwork.viewCount),
                  label: '浏览',
                ),
              ),
              Expanded(
                child: Metric(
                  icon: LucideIcons.bookmark,
                  value: formatCount(bookmarkCount),
                  label: '收藏',
                ),
              ),
              Expanded(
                child: Metric(
                  icon: LucideIcons.heart,
                  value: formatCount(likeCount),
                  label: '喜欢',
                ),
              ),
              Expanded(
                child: Metric(
                  icon: LucideIcons.messageCircle,
                  value: formatCount(artwork.commentCount),
                  label: '评论',
                ),
              ),
            ],
          ),
        ),
        if (artwork.isUgoira) ...[
          Padding(
            padding: EdgeInsets.only(top: adaptive.space(14)),
            child: Container(
              padding: EdgeInsets.all(adaptive.space(13)),
              decoration: BoxDecoration(
                color: ui.soft,
                borderRadius: BorderRadius.circular(adaptive.componentSize(14)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TrIcon(
                    LucideIcons.clapperboard,
                    size: 18,
                    color: context.accent,
                  ),
                  SizedBox(width: adaptive.space(10)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TrText(
                          'Ugoira 动图',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: ui.ink,
                          ),
                        ),
                        SizedBox(height: adaptive.space(3)),
                        if (currentPackage == null)
                          if (ugoiraLoading)
                            const TrBusy(size: 14)
                          else
                            TrText(
                              '载入失败时可重试',
                              style: ui.caption.copyWith(height: 1.5),
                            )
                        else if (ugoiraComplete)
                          TrText(
                            '${currentPackage.frameCount} 帧 · '
                            '${formatDuration(currentPackage.totalDurationMs)} · '
                            '${currentPackage.width}×${currentPackage.height}',
                            style: ui.caption.copyWith(height: 1.5),
                          )
                        else
                          TrText(
                            '${currentPackage.frameCount}/${ugoiraTotalFrames ?? currentPackage.frameCount} 帧',
                            style: ui.caption.copyWith(height: 1.5),
                          ),
                        if (currentPackage != null && ugoiraComplete) ...[
                          SizedBox(height: adaptive.space(5)),
                          Row(
                            children: [
                              TrIcon(
                                LucideIcons.circleCheck,
                                size: 13,
                                color: ui.success,
                              ),
                              SizedBox(width: adaptive.space(5)),
                              Expanded(
                                child: TrText(
                                  ugoiraFromCache
                                      ? '来自本地缓存，无需重新下载'
                                      : '已缓存到本地，再次打开无需下载',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                  background: ui.soft,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: adaptive.space(9)),
            child: TrButton(
              '导出 / 转发动图',
              icon: LucideIcons.share2,
              onPressed: currentPackage == null || !ugoiraComplete
                  ? null
                  : onOpenExport,
            ),
          ),
          if (ugoiraComplete)
            Padding(
              padding: EdgeInsets.only(top: adaptive.space(3)),
              child: TrText(
                '可复制内存中的动态 WebP 直接转发，也可保存 GIF / WebP 到本地。',
                style: ui.caption.copyWith(height: 1.5),
              ),
            ),
        ],
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(16)),
          child: const Divider(),
        ),
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(12)),
          child: TrText(
            '标签',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: ui.ink,
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(5)),
          child: detail.tags.isEmpty
              ? TrText('这个作品没有标签。', style: ui.caption)
              : Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final tag in detail.tags)
                      TagPill(
                        label: tag.name,
                        trailingLabel:
                            tag.translation != null &&
                                tag.translation != tag.name &&
                                tag.translation!.isNotEmpty
                            ? tag.translation
                            : null,
                        dense: true,
                        tooltip: '在 pixiv 搜索标签：${tag.name}',
                        onTap: () => onOpenTagSearch(tag.name),
                      ),
                  ],
                ),
        ),
        if (detail.caption.trim().isNotEmpty) ...[
          Padding(
            padding: EdgeInsets.only(top: adaptive.space(18)),
            child: TrText(
              '作品简介',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: ui.ink,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: adaptive.space(4)),
            child: ExpandableCaption(text: detail.caption.trim()),
          ),
        ],
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(18)),
          child: const Divider(),
        ),
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(2)),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TrLink(
              '在 pixiv 查看原页',
              icon: LucideIcons.externalLink,
              onTap: onOpenPixiv,
            ),
          ),
        ),
        TrText(
          '作品与角色版权归原作者及权利方所有，请尊重创作者的发布规则。',
          style: ui.caption.copyWith(height: 1.5),
        ),
      ],
    );
  }
}
