import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class AuthorProfileSkeleton extends StatelessWidget {
  const AuthorProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    // 与真实组件同步换算，避免加载跳变。
    final adaptive = context.trAdaptive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const TrSkeleton(width: 72, height: 72, radius: 36),
            SizedBox(width: adaptive.space(14)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const TrSkeleton(width: 150, height: 22),
                  SizedBox(height: adaptive.space(9)),
                  const TrSkeleton(width: 105, height: 12),
                  SizedBox(height: adaptive.space(14)),
                  Row(
                    children: [
                      const TrSkeleton(width: 72, height: 28, radius: 14),
                      SizedBox(width: adaptive.space(8)),
                      const TrSkeleton(width: 72, height: 28, radius: 14),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: adaptive.space(18)),
        const TrSkeleton(height: 12),
        SizedBox(height: adaptive.space(8)),
        const FractionallySizedBox(
          widthFactor: .72,
          alignment: Alignment.centerLeft,
          child: TrSkeleton(height: 12),
        ),
        SizedBox(height: adaptive.space(18)),
        const TrSkeleton(height: 46, radius: 23),
      ],
    );
  }
}
