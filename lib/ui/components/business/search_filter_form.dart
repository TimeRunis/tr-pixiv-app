import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/utils/search_options.dart';
import '../../../data/models.dart';
import '../common/tag_pill.dart';

class SearchFilterForm extends StatefulWidget {
  const SearchFilterForm({
    super.key,
    required this.initial,
    required this.allowR18,
  });

  final SearchOptions initial;
  final bool allowR18;

  @override
  State<SearchFilterForm> createState() => _SearchFilterFormState();
}

class _SearchFilterFormState extends State<SearchFilterForm> {
  late SearchOrder _order;
  late SearchMatch _match;
  late SearchType _type;
  late ContentRating _rating;

  @override
  void initState() {
    super.initState();
    _order = widget.initial.order;
    _match = widget.initial.match;
    _type = widget.initial.type;
    _rating = widget.allowR18 ? widget.initial.rating : ContentRating.safe;
  }

  void _reset() {
    setState(() {
      _order = SearchOrder.newest;
      _match = SearchMatch.tag;
      _type = SearchType.all;
      _rating = ContentRating.safe;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    Widget group(String title, String hint, Widget chips, {String? footnote}) =>
        TrColumn(
          padding: EdgeInsets.zero,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 3,
          children: [
            TrText(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: ui.ink,
              ),
            ),
            TrText(hint, style: ui.caption.copyWith(fontSize: 12)),
            Padding(
              padding: EdgeInsets.only(top: adaptive.space(6)),
              child: chips,
            ),
            if (footnote != null)
              Padding(
                padding: EdgeInsets.only(top: adaptive.space(4)),
                child: TrText(
                  footnote,
                  style: ui.caption.copyWith(fontSize: 12, height: 1.45),
                ),
              ),
            Padding(
              padding: EdgeInsets.only(top: adaptive.space(11)),
              child: const Divider(),
            ),
          ],
        );

    return TrColumn(
      padding: EdgeInsets.zero,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        group(
          '匹配方式',
          '决定关键词如何匹配作品',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in SearchMatch.values)
                TrTooltip(
                  value.description,
                  child: TagPill(
                    label: value.label,
                    selected: _match == value,
                    onTap: () => setState(() => _match = value),
                  ),
                ),
            ],
          ),
        ),
        group(
          '排序',
          '按发布时间或人气排序',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in SearchOrder.values)
                TrTooltip(
                  value == SearchOrder.popular
                      ? '按人气排序；需要 pixiv Premium 账号'
                      : '按${value.label}发布时间排序',
                  child: TagPill(
                    label: value == SearchOrder.popular
                        ? '${value.label}（Premium）'
                        : value.label,
                    selected: _order == value,
                    onTap: () => setState(() => _order = value),
                  ),
                ),
            ],
          ),
        ),
        group(
          '作品类型',
          '在插画、动图和漫画之间筛选',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in SearchType.values)
                TagPill(
                  label: value.label,
                  selected: _type == value,
                  onTap: () => setState(() => _type = value),
                ),
            ],
          ),
        ),
        group(
          '内容分级',
          '默认始终为全年龄',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in ContentRating.values)
                Opacity(
                  opacity: value == ContentRating.r18 && !widget.allowR18
                      ? 0.55
                      : 1,
                  child: TrTooltip(
                    value == ContentRating.r18 && !widget.allowR18
                        ? '需要先登录 pixiv，并在设置中开启 R-18 搜索'
                        : value == ContentRating.r18
                        ? '仅显示 R-18 作品'
                        : '只显示全年龄作品',
                    child: TagPill(
                      label: value.label,
                      selected: _rating == value,
                      enabled: value != ContentRating.r18 || widget.allowR18,
                      onTap: value == ContentRating.r18 && !widget.allowR18
                          ? null
                          : () => setState(() => _rating = value),
                    ),
                  ),
                ),
            ],
          ),
          footnote: widget.allowR18
              ? 'R-18 结果可能包含成人内容，请确认你已达到所在地区的法定年龄，并遵守当地法律。'
              : 'R-18 搜索需要先在「设置」中登录 pixiv 并开启「允许搜索 R-18 内容」。',
        ),
        Row(
          children: [
            TrButton('恢复默认', style: TrButtonStyle.ghost, onPressed: _reset),
            const Spacer(),
            TrButton(
              '应用筛选',
              icon: LucideIcons.check,
              onPressed: () => Navigator.of(context).pop(
                SearchOptions(
                  order: _order,
                  match: _match,
                  type: _type,
                  rating: _rating,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
