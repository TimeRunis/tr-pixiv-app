import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class AuthorProfileSkeleton extends StatelessWidget {
  const AuthorProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const TrSkeleton(width: 72, height: 72, radius: 36),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                TrSkeleton(width: 150, height: 22),
                SizedBox(height: 9),
                TrSkeleton(width: 105, height: 12),
                SizedBox(height: 14),
                Row(
                  children: [
                    TrSkeleton(width: 72, height: 28, radius: 14),
                    SizedBox(width: 8),
                    TrSkeleton(width: 72, height: 28, radius: 14),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      const TrSkeleton(height: 12),
      const SizedBox(height: 8),
      const FractionallySizedBox(
        widthFactor: .72,
        alignment: Alignment.centerLeft,
        child: TrSkeleton(height: 12),
      ),
      const SizedBox(height: 18),
      const TrSkeleton(height: 46, radius: 23),
    ],
  );
}
