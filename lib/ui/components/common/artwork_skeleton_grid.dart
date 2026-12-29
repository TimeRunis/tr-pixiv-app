import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class ArtworkSkeletonGrid extends StatelessWidget {
  const ArtworkSkeletonGrid({
    super.key,
    this.count = 8,
    this.minWidth = 188,
    this.maxColumns = 5,
  });

  final int count;
  final double minWidth;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return TrGrid(
      minWidth: minWidth,
      maxColumns: maxColumns,
      gap: 16,
      children: [
        for (var i = 0; i < count; i++)
          TrCard(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 4 / 5,
                  child: ColoredBox(color: ui.soft),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const TrSkeleton(height: 13),
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          const TrSkeleton(width: 18, height: 18, radius: 9),
                          const SizedBox(width: 6),
                          const Expanded(child: TrSkeleton(height: 10)),
                          const SizedBox(width: 18),
                          const TrSkeleton(width: 32, height: 10),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
