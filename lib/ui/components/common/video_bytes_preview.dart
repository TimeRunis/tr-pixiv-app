import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/utils/formatters.dart';

class VideoBytesPreview extends StatelessWidget {
  const VideoBytesPreview({super.key, required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    final adaptive = context.trAdaptive;
    return Container(
      height: adaptive.componentSize(190),
      decoration: BoxDecoration(
        color: const Color(0xff111315),
        borderRadius: BorderRadius.circular(adaptive.componentSize(14)),
      ),
      child: Center(
        child: TrColumn(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            TrIcon(LucideIcons.video, size: 28, color: Colors.white70),
            TrText(
              'MP4 已生成，可保存到设备',
              background: const Color(0xff111315),
              style: const TextStyle(fontSize: 12),
            ),
            TrText(
              formatBytes(bytes.length),
              background: const Color(0xff111315),
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
