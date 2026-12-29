import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/utils/formatters.dart';

class CacheRow extends StatelessWidget {
  const CacheRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.bytes,
    required this.busy,
    required this.onClear,
  });

  final String title;
  final String subtitle;
  final int bytes;
  final bool busy;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    return TrMenuRow(
      title,
      subtitle: TrText(subtitle, style: ui.caption),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TrText(
            formatBytes(bytes),
            style: ui.caption.copyWith(fontWeight: FontWeight.w600),
          ),
          SizedBox(width: adaptive.space(4)),
          TextButton(
            onPressed: onClear,
            child: TrText(busy ? '清理中…' : '清理', autoContrast: false),
          ),
        ],
      ),
    );
  }
}
