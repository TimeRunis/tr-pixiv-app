import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tr_pixiv/app.dart';
import 'package:tr_pixiv/core/controllers/app_controller.dart';
import 'package:tr_pixiv/core/services/credential_store.dart';
import 'package:tr_pixiv/data/pixiv_client.dart';
import 'package:tr_pixiv/ui/components/business/artwork_card.dart';

const _proxy = 'http://127.0.0.1:7897';
const _promoPath = '../docs/promo';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadFonts);

  testWidgets('live Windows appearance', (tester) async {
    await _setSurface(tester, const Size(1440, 1080));
    final controller = await _mountLive(tester, showWindowChrome: true);
    await _openLiveSearch(tester);
    await _golden(tester, 'windows-light.png');

    await controller.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    await _golden(tester, 'windows-dark.png');
  });

  testWidgets('live mobile appearance', (tester) async {
    await _setSurface(tester, const Size(390, 844));
    await _mountLive(tester);
    await _openLiveSearch(tester);
    await _golden(tester, 'mobile-top.png');

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -420));
    await tester.pumpAndSettle();
    await _golden(tester, 'mobile-scroll.png');
  });
}

Future<void> _setSurface(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<AppController> _mountLive(
  WidgetTester tester, {
  bool showWindowChrome = false,
}) async {
  SharedPreferences.setMockInitialValues({
    AppController.clipboardKey: false,
    AppController.proxyKey: _proxy,
    AppController.themeKey: 'light',
  });
  final prefs = await SharedPreferences.getInstance();
  final client = PixivClient(timeout: const Duration(seconds: 35));
  final controller = AppController(
    api: client,
    credentials: MemoryCredentialStore(),
    prefs: prefs,
  );
  await controller.initialize();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    PixivApp(controller: controller, showWindowChrome: showWindowChrome),
  );
  await tester.pump();
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _openLiveSearch(WidgetTester tester) async {
  await tester.tap(find.text('搜索').first);
  await tester.pumpAndSettle();
  final searchField = find.byType(TextField).first;
  await tester.enterText(searchField, '風景');
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 8)));
  await tester.pump();

  if (find.byType(ArtworkCard).evaluate().isEmpty) {
    throw StateError('pixiv 实时搜索没有完成，请检查本地 HTTP 代理 $_proxy。');
  }

  await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 5)));
  await tester.pump();
}

Future<void> _golden(WidgetTester tester, String name) async {
  await tester.pump();
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('$_promoPath/$name'),
  );
}

Future<void> _loadFonts() async {
  final yahei = FontLoader('Microsoft YaHei UI');
  for (final file in [
    'C:/Windows/Fonts/msyh.ttc',
    'C:/Windows/Fonts/msyhbd.ttc',
  ]) {
    final bytes = await File(file).readAsBytes();
    yahei.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  }
  await yahei.load();
  final materialIcons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await materialIcons.load();
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
    ..addFont(
      rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
    );
  await lucide.load();
}
