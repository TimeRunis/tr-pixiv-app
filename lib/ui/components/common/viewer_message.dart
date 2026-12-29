import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

/// 查看器深色背景。
const viewerBackground = Color(0xff0f1115);

class ViewerMessage extends StatelessWidget {
  const ViewerMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TrIcon(icon, size: 32, color: Colors.white70),
          const SizedBox(height: 14),
          TrText(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            background: viewerBackground,
          ),
          const SizedBox(height: 7),
          TrText(
            detail,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, height: 1.55),
            background: viewerBackground,
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}
