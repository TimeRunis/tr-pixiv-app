import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class MenuActionRow extends StatelessWidget {
  const MenuActionRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return TrMenuRow(
      title,
      subtitle: TrText(subtitle, style: ui.caption),
      trailing: TextButton(
        onPressed: onAction,
        child: TrText(actionLabel, autoContrast: false),
      ),
    );
  }
}
