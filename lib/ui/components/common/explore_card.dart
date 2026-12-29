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
    return TrCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: context.selectionTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: TrIcon(icon, size: 18, color: context.accent),
          ),
          const SizedBox(height: 9),
          TrText(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: ui.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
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
