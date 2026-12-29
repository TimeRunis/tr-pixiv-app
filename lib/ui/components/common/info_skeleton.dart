import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class InfoSkeleton extends StatelessWidget {
  const InfoSkeleton({super.key, required this.showHeader});

  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    // 与真实组件同步换算，避免加载跳变。
    final adaptive = context.trAdaptive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) ...[
          Row(
            children: [
              TrSkeleton(width: 42, height: 42, radius: 21),
              SizedBox(width: adaptive.space(11)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TrSkeleton(width: 100, height: 13),
                    SizedBox(height: adaptive.space(8)),
                    TrSkeleton(width: 160, height: 10),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: adaptive.space(22)),
          TrSkeleton(height: 21),
          SizedBox(height: adaptive.space(9)),
          TrSkeleton(width: 190, height: 21),
        ],
        ...[
          SizedBox(height: adaptive.space(24)),
          Row(
            children: [
              Expanded(child: TrSkeleton(height: 38)),
              SizedBox(width: adaptive.space(10)),
              Expanded(child: TrSkeleton(height: 38)),
              SizedBox(width: adaptive.space(10)),
              Expanded(child: TrSkeleton(height: 38)),
              SizedBox(width: adaptive.space(10)),
              Expanded(child: TrSkeleton(height: 38)),
            ],
          ),
          SizedBox(height: adaptive.space(24)),
          TrSkeleton(height: 46, radius: 23),
          SizedBox(height: adaptive.space(26)),
          TrSkeleton(height: 13, width: 80),
          SizedBox(height: adaptive.space(12)),
          Row(
            children: [
              TrSkeleton(width: 70, height: 28, radius: 14),
              SizedBox(width: adaptive.space(8)),
              TrSkeleton(width: 84, height: 28, radius: 14),
              SizedBox(width: adaptive.space(8)),
              TrSkeleton(width: 64, height: 28, radius: 14),
            ],
          ),
        ],
      ],
    );
  }
}
