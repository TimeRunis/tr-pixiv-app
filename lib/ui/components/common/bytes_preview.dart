import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class BytesPreview extends StatelessWidget {
  const BytesPreview({super.key, required this.bytes, required this.label});

  final Uint8List bytes;
  final String label;

  @override
  Widget build(BuildContext context) {
    final adaptive = context.trAdaptive;
    return Container(
      height: adaptive.componentSize(190),
      decoration: BoxDecoration(
        color: const Color(0xff111315),
        borderRadius: BorderRadius.circular(adaptive.componentSize(14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Center(
        child: TrImage.memory(
          bytes,
          fit: BoxFit.contain,
          semanticLabel: label,
          borderRadius: BorderRadius.zero,
          placeholder: const SizedBox.shrink(),
          errorBuilder: (_, _, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TrIcon(
                LucideIcons.imageOff,
                size: 24,
                color: Colors.white70,
              ),
              SizedBox(height: adaptive.space(8)),
              TrText(
                '无法预览，仍可保存',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, height: 1.45),
                background: const Color(0xff111315),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
