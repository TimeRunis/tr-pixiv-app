import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/controllers/app_controller.dart';
import 'account_summary_card.dart';

class AppSidebar extends StatelessWidget {
  const AppSidebar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelect,
    required this.controller,
    required this.showBrand,
  });

  final List<TrDestination> items;
  final int index;
  final ValueChanged<int> onSelect;
  final AppController controller;
  final bool showBrand;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return ColoredBox(
      color: ui.canvas,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: ui.line)),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, showBrand ? 22 : 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showBrand) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: context.accent,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: TrIcon(
                          LucideIcons.sparkles,
                          size: 21,
                          color: readableOn(context.accent),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TrText(
                              'TR Pixiv',
                              style: TextStyle(
                                color: ui.ink,
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            TrText('专注看图与发现', style: ui.caption),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
              ] else ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
                  child: TrText(
                    '浏览',
                    style: ui.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
              TrNavigationBar(
                items: items,
                index: index,
                onChanged: onSelect,
                axis: Axis.vertical,
              ),
              const SizedBox(height: 24),
              const TrDivider(),
              const Spacer(),
              AccountSummaryCard(
                controller: controller,
                onTap: () => onSelect(3),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: TrText(
                  '非 pixiv 官方应用\n作品版权归原作者所有',
                  style: ui.caption.copyWith(height: 1.6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
