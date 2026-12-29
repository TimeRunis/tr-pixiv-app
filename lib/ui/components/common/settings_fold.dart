import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class SettingsFold extends StatelessWidget {
  const SettingsFold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.expanded,
    required this.onToggle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) => TrAccordion(
    title: title,
    expanded: expanded,
    onChanged: (_) => onToggle(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrText(subtitle, style: context.ui.caption),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}
