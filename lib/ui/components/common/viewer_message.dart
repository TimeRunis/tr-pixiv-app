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
  Widget build(BuildContext context) {
    final adaptive = context.trAdaptive;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(adaptive.space(28)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TrIcon(icon, size: 32, color: Colors.white70),
            SizedBox(height: adaptive.space(14)),
            TrText(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              background: viewerBackground,
            ),
            SizedBox(height: adaptive.space(7)),
            TrText(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, height: 1.55),
              background: viewerBackground,
            ),
            if (action != null) ...[
              SizedBox(height: adaptive.space(16)),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
