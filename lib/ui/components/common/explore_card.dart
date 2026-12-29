import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class ExploreCard extends StatelessWidget {
  const ExploreCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    return TrCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: adaptive.componentSize(38),
            height: adaptive.componentSize(38),
            decoration: BoxDecoration(
              color: context.selectionTint,
              borderRadius: BorderRadius.circular(adaptive.componentSize(12)),
            ),
            child: TrIcon(icon, size: 18, color: context.accent),
          ),
          SizedBox(height: adaptive.space(9)),
          TrText(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: ui.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: adaptive.space(3)),
          TrText(
            subtitle,
            textAlign: TextAlign.center,
            style: ui.caption.copyWith(fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}
