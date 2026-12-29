import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/controllers/app_controller.dart';
import '../common/adaptive_tab_padding.dart';

class ImageQualitySettingCard extends StatelessWidget {
  const ImageQualitySettingCard({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    return TrCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 9),
      child: TrColumn(
        padding: EdgeInsets.zero,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 3,
        children: [
          TrText(
            '默认图片画质',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: ui.ink,
            ),
          ),
          TrText(
            '标准图为 1200px，加载更快；原图更清晰、体积更大。查看器里仍可临时切换。',
            style: ui.caption.copyWith(height: 1.5),
          ),
          Padding(
            padding: EdgeInsets.only(top: adaptive.space(7)),
            child: TrTabs(
              const ['标准', '原图'],
              controller.defaultOriginalImage ? 1 : 0,
              (index) => controller.setDefaultOriginalImage(index == 1),
              tabPaddingBuilder: adaptiveTabPadding,
            ),
          ),
        ],
      ),
    );
  }
}
