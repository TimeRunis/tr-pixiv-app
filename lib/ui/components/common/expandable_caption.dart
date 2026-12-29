import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class ExpandableCaption extends StatefulWidget {
  const ExpandableCaption({super.key, required this.text});

  final String text;

  @override
  State<ExpandableCaption> createState() => _ExpandableCaptionState();
}

class _ExpandableCaptionState extends State<ExpandableCaption> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final needsToggle =
        widget.text.length > 180 || '\n'.allMatches(widget.text).length > 4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectionArea(
          child: TrText(
            widget.text,
            maxLines: _expanded ? null : 6,
            overflow: _expanded ? null : TextOverflow.ellipsis,
            style: TextStyle(
              color: ui.ink.withValues(alpha: 0.86),
              fontSize: 13.5,
              height: 1.7,
            ),
          ),
        ),
        if (needsToggle)
          Padding(
            padding: EdgeInsets.only(top: adaptive.space(2)),
            child: TextButton(
              onPressed: () => setState(() => _expanded = !_expanded),
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 36),
                padding: EdgeInsets.symmetric(horizontal: adaptive.space(4)),
              ),
              child: TrText(_expanded ? '收起简介' : '展开全部简介', autoContrast: false),
            ),
          ),
      ],
    );
  }
}
