import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tr_pixiv/ui/components/common/artwork_scroll_view.dart';

void main() {
  testWidgets('作品瀑布流滚动超过阈值后可以回到顶部', (tester) async {
    tester.view.physicalSize = const Size(390, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: ArtworkScrollView(
          slivers: [
            SliverList.builder(
              itemCount: 40,
              itemBuilder: (_, index) =>
                  SizedBox(height: 48, child: Center(child: Text('作品 $index'))),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable);
    await tester.drag(scrollable, const Offset(0, -520));
    await tester.pumpAndSettle();
    expect(find.byTooltip('回到顶部'), findsOneWidget);

    await tester.tap(find.byTooltip('回到顶部'));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(scrollable).position.pixels, 0);
  });
}
