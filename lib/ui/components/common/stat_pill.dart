import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class StatPill extends StatelessWidget {
  const StatPill({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: adaptive.space(10),
        vertical: adaptive.space(6),
      ),
      decoration: BoxDecoration(
        color: ui.soft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TrIcon(icon, size: 13, color: ui.muted),
          SizedBox(width: adaptive.space(5)),
          TrText(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: ui.ink,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
