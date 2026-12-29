import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart'
    show
        PointerDeviceKind,
        kBackMouseButton,
        kForwardMouseButton,
        kSecondaryMouseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:tr_pixiv/app.dart';
import 'package:tr_pixiv/core/controllers/app_controller.dart';
import 'package:tr_pixiv/core/services/app_update.dart';
import 'package:tr_pixiv/core/services/credential_store.dart';
import 'package:tr_pixiv/core/services/network_proxy.dart';
import 'package:tr_pixiv/data/artwork_image_exporter.dart';
import 'package:tr_pixiv/data/models.dart';
import 'package:tr_pixiv/data/pixiv_cache.dart';
import 'package:tr_pixiv/data/ugoira_codec.dart';
import 'package:tr_pixiv/data/ugoira_exporter.dart';
import 'package:tr_pixiv/ui/components/business/artwork_card.dart';
import 'package:tr_pixiv/ui/components/business/artwork_masonry_sliver.dart';
import 'package:tr_pixiv/ui/components/common/tag_pill.dart';
import 'package:tr_pixiv/ui/pages/author_page.dart';
import 'package:tr_pixiv/ui/pages/artwork_page.dart';
import 'package:tr_pixiv/ui/sheets/login_sheet.dart' show pixivLoginUrl;
import 'package:tr_pixiv/ui/sheets/ugoira_export_sheet.dart';
import 'package:tr_pixiv/ui/shell/window_chrome.dart';

import 'support/fake_pixiv_api.dart';
import 'support/fixtures.dart';

void _setSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _mockClipboardText(String text) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') {
          return <String, dynamic>{'text': text};
        }
        return null;
      });
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );
}

Future<AppController> _makeController(
  FakePixivApi api, {
  Map<String, Object> prefs = const {},
  UgoiraExporter? exporter,
  PixivCache? cache,
  ArtworkImageExporter? imageExporter,
  PixivImageFetcher? imageFetcher,
  ProxyTester? proxyTester,
  CredentialStore? credentials,
  bool signedIn = false,
  AppUpdateChecker? updateChecker,
  AppUpdateDownloader? updateDownloader,
  AppUpdateExtractor? updateExtractor,
  DirectoryPicker? directoryPicker,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final instance = await SharedPreferences.getInstance();
  final controller = AppController(
    api: api,
    credentials: credentials ?? MemoryCredentialStore(),
    prefs: instance,
    exporter: exporter,
    cache: cache,
    imageExporter: imageExporter,
    imageFetcher: imageFetcher,
    proxyTester: proxyTester,
    updateChecker: updateChecker,
    updateDownloader: updateDownloader,
    updateExtractor: updateExtractor,
    directoryPicker: directoryPicker,
  );
  await controller.initialize();
  if (signedIn) {
    await controller.connectSession('12345678_abcdef1234');
  }
  addTearDown(controller.dispose);
  return controller;
}

Future<void> _pumpApp(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(PixivApp(controller: controller));
  await tester.pump();
  await tester.pumpAndSettle();
}

Offset _imageMenuOrigin(WidgetTester tester) {
  final panel = find.ancestor(
    of: find.byType(MenuItemButton).first,
    matching: find.byType(Material),
  );
  return tester.getTopLeft(panel.first);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('启动时自动打开剪贴板里的 pixiv 作品', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    _mockClipboardText('快看这个作品 https://www.pixiv.net/artworks/1001');
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: true},
    );

    await _pumpApp(tester, controller);

    expect(find.byType(ArtworkPage), findsOneWidget);
    expect(api.artworkIds, ['1001']);
    expect(controller.recentArtworks.first.id, '1001');
    expect(find.text('星海の少女'), findsWidgets);
    expect(find.text('オリジナル'), findsOneWidget);
    expect(find.text('在 pixiv 查看原页'), findsOneWidget);
  });

  testWidgets('关闭启动读取时不会访问剪贴板', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );

    await _pumpApp(tester, controller);

    expect(find.byType(ArtworkPage), findsNothing);
    expect(find.text('发现'), findsWidgets);
    expect(
      find.byKey(const ValueKey('recommended-artwork-2500')),
      findsOneWidget,
    );
  });

  testWidgets('发现页两个入口在窄屏和宽屏都按图标、标题、描述居中排列', (tester) async {
    _setSurface(tester, const Size(360, 800));
    final controller = await _makeController(FakePixivApi());
    await _pumpApp(tester, controller);

    void checkCard(IconData icon, String title, String subtitle) {
      final label = find.text(title);
      final card = find
          .ancestor(of: label, matching: find.byType(TrCard))
          .first;
      final symbol = find.descendant(of: card, matching: find.byIcon(icon));
      final description = find.text(subtitle);
      expect(
        tester.getBottomLeft(symbol).dy,
        lessThan(tester.getTopLeft(label).dy),
      );
      expect(
        tester.getBottomLeft(label).dy,
        lessThan(tester.getTopLeft(description).dy),
      );
      for (final item in [symbol, label, description]) {
        expect(
          tester.getCenter(item).dx,
          closeTo(tester.getCenter(card).dx, 1),
        );
      }
    }

    for (final size in [const Size(360, 800), const Size(1280, 960)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      checkCard(LucideIcons.trophy, 'pixiv 排行榜', '每日榜单与人气作品');
      checkCard(LucideIcons.history, '最近浏览', '继续查看打开过的作品');
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.text('最近浏览'));
    await tester.pumpAndSettle();
    expect(find.text('还没有浏览记录'), findsOneWidget);
  });

  testWidgets('从发现页打开排行榜，切换周榜会重新请求', (tester) async {
    _setSurface(tester, const Size(1440, 960));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);

    expect(api.rankingModes, isEmpty);
    await tester.tap(find.text('pixiv 排行榜'));
    await tester.pumpAndSettle();
    expect(api.rankingModes.last, RankingMode.daily);
    expect(api.rankingPages.last, 1);
    expect(find.byKey(const ValueKey('ranking-artwork-2001')), findsOneWidget);
    expect(find.text('高收藏精选'), findsNothing);

    await tester.tap(find.text('周榜'));
    await tester.pumpAndSettle();

    expect(api.rankingModes.last, RankingMode.weekly);
    expect(find.byKey(const ValueKey('ranking-artwork-2001')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('点击精选标签直接发起标签搜索', (tester) async {
    _setSurface(tester, const Size(1280, 1050));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);

    await tester.tap(find.text('搜索').first);
    await tester.pumpAndSettle();
    expect(find.text('高收藏精选'), findsOneWidget);
    expect(find.text('画风与技法'), findsOneWidget);

    final card = find.byKey(const ValueKey('quality-10000users入り'));
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(api.searchQueries.last.keyword, '10000users入り');
    expect(api.searchQueries.last.match, SearchMatch.tag);
    expect(api.searchQueries.last.rating, ContentRating.safe);
    expect(find.text('“10000users入り” 的搜索结果'), findsOneWidget);
    expect(find.byKey(const ValueKey('search-artwork-1001')), findsOneWidget);
  });

  testWidgets('输入时显示内置与在线补全，选择候选项后立即搜索', (tester) async {
    _setSurface(tester, const Size(1280, 1050));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);

    await tester.tap(find.text('搜索').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '星');
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump();

    expect(api.autocompleteWords, contains('星'));
    expect(find.byKey(const ValueKey('tag-option-星空')), findsOneWidget);
    expect(find.byKey(const ValueKey('tag-option-星降る夜')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tag-option-星空')));
    await tester.pumpAndSettle();

    expect(api.searchQueries.last.keyword, '星空');
    expect(api.searchQueries.last.match, SearchMatch.tag);
    expect(find.text('“星空” 的搜索结果'), findsOneWidget);
    expect(find.byKey(const ValueKey('search-artwork-1001')), findsOneWidget);
    expect(controller.searchHistory.first, '星空');
    expect(tester.takeException(), isNull);
  });

  testWidgets('作品标签可进入标签搜索，筛选面板会更新搜索条件', (tester) async {
    _setSurface(tester, const Size(1280, 1050));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: true},
    );
    await _pumpApp(tester, controller);

    await tester.tap(find.text('オリジナル'));
    await tester.pumpAndSettle();
    expect(find.text('标签：オリジナル'), findsOneWidget);
    expect(api.searchQueries.last.keyword, 'オリジナル');
    expect(find.text('“オリジナル” 的搜索结果'), findsOneWidget);

    await tester.tap(find.text('标签 · 最新 · 全部 · 全年龄'));
    await tester.pumpAndSettle();
    expect(find.text('搜索筛选'), findsOneWidget);
    await tester.tap(find.text('标题 / 简介'));
    await tester.tap(find.text('热门（Premium）'));
    await tester.tap(find.text('动图'));
    final apply = find.text('应用筛选');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();

    final query = api.searchQueries.last;
    expect(query.keyword, 'オリジナル');
    expect(query.match, SearchMatch.title);
    expect(query.order, SearchOrder.popular);
    expect(query.type, SearchType.ugoira);
    expect(query.rating, ContentRating.safe);
    expect(find.text('标题 / 简介 · 热门 · 动图 · 全年龄'), findsOneWidget);
  });

  testWidgets('空关键词搜索给出输入提示', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);
    await tester.tap(find.text('搜索').first);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, '搜索'));
    await tester.pump();

    expect(api.searchQueries, isEmpty);
    expect(find.text('请输入标签、作品名或画师名。'), findsOneWidget);
  });

  testWidgets('设置页可以切换深色主题并持久化', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);

    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();
    expect(find.text('pixiv 账号'), findsOneWidget);
    expect(find.text('外观'), findsOneWidget);

    await tester.ensureVisible(find.text('深色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();

    expect(controller.themeMode, ThemeMode.dark);
    expect(controller.prefs.getString(AppController.themeKey), 'dark');
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });

  testWidgets('设置页把账号与外观置顶，其余内容默认折叠且可展开', (tester) async {
    _setSurface(tester, const Size(1280, 1050));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);
    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();

    expect(find.text('pixiv 账号'), findsOneWidget);
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('默认图片画质'), findsOneWidget);
    expect(find.text('浏览与链接'), findsOneWidget);
    expect(find.text('缓存'), findsOneWidget);
    expect(find.text('本地数据'), findsOneWidget);
    expect(find.text('更新'), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('pixiv 账号')).dy,
      lessThan(tester.getTopLeft(find.text('外观')).dy),
    );
    expect(
      tester.getTopLeft(find.text('外观')).dy,
      lessThan(tester.getTopLeft(find.text('浏览与链接')).dy),
    );
    // 除账号、外观外，其他分组内容默认不展开。
    expect(find.text('启动时读取剪贴板中的 pixiv 链接'), findsNothing);
    expect(find.text('代理连接'), findsNothing);
    expect(find.text('缓存文件夹'), findsNothing);
    expect(find.text('搜索历史'), findsNothing);
    expect(find.text('更新检查频率'), findsNothing);
    expect(find.textContaining('第三方非官方客户端'), findsNothing);

    await tester.ensureVisible(find.text('浏览与链接'));
    await tester.tap(find.text('浏览与链接'));
    await tester.pumpAndSettle();
    expect(find.text('启动时读取剪贴板中的 pixiv 链接'), findsOneWidget);
    expect(find.text('代理连接'), findsOneWidget);
    expect(find.text('更新检查频率'), findsNothing);

    // 外观中的默认图片画质设置：默认标准，可改为原图并持久化。
    expect(controller.defaultOriginalImage, isFalse);
    await tester.ensureVisible(find.text('原图'));
    await tester.tap(find.text('原图'));
    await tester.pumpAndSettle();
    expect(controller.defaultOriginalImage, isTrue);
    expect(
      controller.prefs.getBool(AppController.defaultOriginalImageKey),
      isTrue,
    );

    await tester.ensureVisible(find.text('浏览与链接'));
    await tester.tap(find.text('浏览与链接'));
    await tester.pumpAndSettle();
    expect(find.text('启动时读取剪贴板中的 pixiv 链接'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('蓝色主按钮自动使用白字并与正文共享字体回退', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);
    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();

    final primaryButton = find.widgetWithText(FilledButton, '登录 pixiv');
    final buttonText = tester.widget<RichText>(
      find.descendant(
        of: primaryButton,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is RichText && widget.text.toPlainText() == '登录 pixiv',
        ),
      ),
    );
    final bodyText = tester.widget<RichText>(
      find
          .descendant(
            of: find.text('管理 pixiv 账号、内容偏好与本地浏览数据。'),
            matching: find.byType(RichText),
          )
          .first,
    );

    expect(buttonText.text.style?.fontFamily, 'Microsoft YaHei UI');
    expect(buttonText.text.style?.fontFamilyFallback, contains('Segoe UI'));
    // 新版 tr_flutter_ui 的 readableOn 阈值让品牌蓝主按钮自动使用白字。
    expect(buttonText.text.style?.color, Colors.white);
    expect(bodyText.text.style?.fontFamily, 'Microsoft YaHei UI');
    expect(buttonText.text.style?.fontFamily, bodyText.text.style?.fontFamily);
  });

  testWidgets('窄屏下发现、搜索和设置页面都不溢出', (tester) async {
    _setSurface(tester, const Size(390, 760));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);
    expect(tester.takeException(), isNull);
    expect(find.byType(TrFloatingFilters), findsOneWidget);
    expect(find.byType(TrNavigationBar), findsNothing);
    expect(find.byType(BackdropFilter), findsWidgets);
    expect(
      find.byKey(const ValueKey('recommended-artwork-2500')),
      findsOneWidget,
    );

    await tester.tap(find.text('搜索').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('高收藏精选'), findsOneWidget);

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('pixiv 账号'), findsOneWidget);
  });

  testWidgets('窄屏浮动导航可按住拖动透镜切换页面', (tester) async {
    _setSurface(tester, const Size(390, 844));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);
    final bar = find.byType(TrFloatingFilters);
    expect(bar, findsOneWidget);
    Offset navCenter(String label) =>
        tester.getCenter(find.descendant(of: bar, matching: find.text(label)));
    final start = navCenter('发现');
    final end = navCenter('设置');
    final gesture = await tester.startGesture(start);
    await tester.pump();
    for (var i = 1; i <= 6; i++) {
      await gesture.moveTo(Offset.lerp(start, end, i / 6)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byKey(const ValueKey('liquid-lens')), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('pixiv 账号'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('未登录的关注页显示登录提示并可跳到设置', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);

    await tester.tap(find.text('关注').first);
    await tester.pumpAndSettle();
    expect(find.text('登录后查看已关注画师的新作'), findsOneWidget);
    expect(api.followingPages, isEmpty);

    await tester.tap(find.text('去设置登录'));
    await tester.pumpAndSettle();
    expect(find.text('pixiv 账号'), findsOneWidget);
  });

  testWidgets('关注页的 R-18 独立开关会重新请求并持久化，退出时重置', (tester) async {
    _setSurface(tester, const Size(1280, 1000));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
      signedIn: true,
    );
    await _pumpApp(tester, controller);

    await tester.tap(find.text('关注').first);
    await tester.pumpAndSettle();
    expect(api.followingPages, [1]);
    expect(api.followingIncludeR18, [false]);
    expect(
      find.byKey(const ValueKey('following-artwork-3001')),
      findsOneWidget,
    );
    expect(find.text('关注页显示 R-18 内容'), findsOneWidget);
    expect(controller.followingR18, isFalse);

    // 搜索的 R-18 设置与关注页相互独立，不应影响关注新作的范围。
    await controller.setAllowR18(true);
    await tester.pumpAndSettle();
    expect(api.followingPages, [1]);
    expect(api.followingIncludeR18, [false]);
    expect(controller.followingR18, isFalse);

    await tester.tap(find.byKey(const ValueKey('following-r18-switch')));
    await tester.pumpAndSettle();
    expect(api.followingPages, [1, 1]);
    expect(api.followingIncludeR18, [false, true]);
    expect(controller.followingR18, isTrue);
    expect(controller.prefs.getBool(AppController.followingR18Key), isTrue);
    expect(
      tester
          .widget<TrSwitch>(find.byKey(const ValueKey('following-r18-switch')))
          .value,
      isTrue,
    );
    expect(
      find.byKey(const ValueKey('following-artwork-3001')),
      findsOneWidget,
    );

    await controller.signOut();
    await tester.pumpAndSettle();
    expect(controller.followingR18, isFalse);
    expect(controller.prefs.getBool(AppController.followingR18Key), isFalse);
    expect(find.text('登录后查看已关注画师的新作'), findsOneWidget);
  });

  testWidgets('点击作品作者进入画师主页，并可关注与取消关注', (tester) async {
    _setSurface(tester, const Size(1280, 1000));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
      signedIn: true,
    );
    await _pumpApp(tester, controller);

    await tester.tap(find.byKey(const ValueKey('artwork-author-2500')));
    await tester.pumpAndSettle();
    expect(find.byType(AuthorPage), findsOneWidget);
    expect(api.userProfileIds, ['9001']);
    expect(api.userWorksRequests, isNotEmpty);
    expect(find.text('@hidano'), findsOneWidget);
    expect(find.text('50 关注'), findsOneWidget);
    expect(find.text('画师作品 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('author-artwork-7001')), findsOneWidget);

    final followButton = find.byKey(const ValueKey('author-follow-button'));
    expect(
      find.descendant(of: followButton, matching: find.text('关注')),
      findsOneWidget,
    );
    await tester.tap(followButton);
    await tester.pumpAndSettle();
    expect(api.followedUsers, ['9001']);
    expect(controller.followRevision, 1);
    expect(find.text('已关注'), findsOneWidget);

    await tester.tap(followButton);
    await tester.pumpAndSettle();
    expect(find.text('取消关注 灯野？'), findsOneWidget);
    await tester.tap(find.text('取消关注').last);
    await tester.pumpAndSettle();
    expect(api.unfollowedUsers, ['9001']);
    expect(controller.followRevision, 2);
    expect(
      find.descendant(of: followButton, matching: find.text('关注')),
      findsOneWidget,
    );
  });

  testWidgets('作品详情的作者栏可以打开画师主页', (tester) async {
    _setSurface(tester, const Size(1280, 1000));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: true},
    );
    await _pumpApp(tester, controller);
    expect(find.byType(ArtworkPage), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('artwork-author-link')));
    await tester.pumpAndSettle();
    expect(find.byType(AuthorPage), findsOneWidget);
    expect(api.userProfileIds, ['9001']);
  });

  testWidgets('作品详情作者行使用 TrRow 并显示卡片头像', (tester) async {
    _setSurface(tester, const Size(1280, 1000));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final controller = await _makeController(
      FakePixivApi(),
      prefs: const {AppController.clipboardKey: true},
    );
    await _pumpApp(tester, controller);

    final authorRow = find.byKey(const ValueKey('artwork-author-link'));
    expect(tester.widget<TrRow>(authorRow), isA<TrRow>());
    final avatar = find.descendant(
      of: authorRow,
      matching: find.byType(TrAvatar),
    );
    expect(avatar, findsWidgets);
    expect(
      tester.widgetList<TrAvatar>(avatar).any((item) => item.image != null),
      isTrue,
    );
  });

  testWidgets('Windows 鼠标侧键可以返回并从前进栈恢复画师页', (tester) async {
    _setSurface(tester, const Size(1280, 1000));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: true},
    );
    await _pumpApp(tester, controller);
    expect(find.byType(ArtworkPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('artwork-author-link')));
    await tester.pumpAndSettle();
    expect(find.byType(AuthorPage), findsOneWidget);

    final back = await tester.startGesture(
      tester.getCenter(find.byType(AuthorPage)),
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await back.up();
    await tester.pumpAndSettle();
    expect(find.byType(AuthorPage), findsNothing);
    expect(find.byType(ArtworkPage), findsOneWidget);

    final forward = await tester.startGesture(
      tester.getCenter(find.byType(ArtworkPage)),
      kind: PointerDeviceKind.mouse,
      buttons: kForwardMouseButton,
    );
    await forward.up();
    await tester.pumpAndSettle();
    expect(find.byType(AuthorPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('动图卡片缩略图显示播放按钮，不再使用动图文字角标', (tester) async {
    final api = FakePixivApi();
    final controller = await _makeController(api, prefs: const {});
    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          theme: trTheme(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 260,
                child: ArtworkCard(
                  artwork: sampleArtwork(id: '7001', ugoira: true),
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('ugoira-play-7001')), findsOneWidget);
    expect(find.text('动图'), findsNothing);
  });

  testWidgets('作品卡片标题、头像和作者名的 Hero 在详情返回前后保持配对', (tester) async {
    _setSurface(tester, const Size(1280, 1000));
    final artwork = sampleArtwork(
      id: '7002',
      title: '预览标题很长时在卡片上省略，在详情中完整展示' * 2,
    );
    final api = FakePixivApi();
    final controller = await _makeController(api);
    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          theme: trTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: SizedBox(
                width: 220,
                child: ArtworkCard(
                  artwork: artwork,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ArtworkPage(artworkId: artwork.id, preview: artwork),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Finder hero(String part) => find.byWidgetPredicate(
      (widget) => widget is Hero && widget.tag == (artwork, part),
    );
    void checkHeroes(String title) {
      expect(hero('avatar'), findsOneWidget);
      expect(hero('name'), findsOneWidget);
      expect(
        find.descendant(of: hero('title'), matching: find.text(title)),
        findsOneWidget,
      );
    }

    checkHeroes(artwork.title);
    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          theme: trTheme(),
          home: ArtworkPage(artworkId: artwork.id, preview: artwork),
        ),
      ),
    );
    await tester.pump();
    expect(hero('title'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('动图播放默认隐藏控制条，点击画面显示，再点隐藏', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final zip = _zipUgoiraFrames([
      _solidPng(230, 30, 40),
      _solidPng(30, 80, 230),
    ]);
    final api = FakePixivApi(ugoira: true)..downloadable = zip;
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: true},
    );
    await tester.pumpWidget(PixivApp(controller: controller));
    await tester.pump();
    await tester.pump();
    for (var i = 0; i < 80; i++) {
      if (find.byKey(const ValueKey('ugoira-frame')).evaluate().isNotEmpty) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.byType(ArtworkPage), findsOneWidget);
    expect(find.byKey(const ValueKey('ugoira-frame')), findsOneWidget);
    expect(find.byKey(const ValueKey('ugoira-controls')), findsNothing);

    final frameCenter = tester.getCenter(
      find.byKey(const ValueKey('ugoira-frame')),
    );
    await tester.tapAt(frameCenter);
    await tester.pump();
    expect(find.byKey(const ValueKey('ugoira-controls')), findsOneWidget);
    expect(find.byTooltip('暂停动图'), findsOneWidget);

    await tester.tapAt(frameCenter);
    await tester.pump();
    expect(find.byKey(const ValueKey('ugoira-controls')), findsNothing);

    // 逐帧播放不得经过占位分支：显示控制条读取帧计数，定时器推进一帧后
    // 计数必须翻转，且播放期间不出现占位转圈（TrImage frameBuilder 回归）。
    await tester.tapAt(frameCenter);
    await tester.pump();
    final counterBefore = _ugoiraFrameCounter(tester);
    await tester.pump(const Duration(milliseconds: 150));
    expect(_ugoiraFrameCounter(tester), isNot(counterBefore));
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // 释放播放器计时器，避免测试结束后仍有待触发的帧回调。
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('普通图片默认隐藏悬浮控件，点画面显示，点控制按钮不会误隐藏', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: true},
    );
    await _pumpApp(tester, controller);
    expect(find.byType(ArtworkPage), findsOneWidget);
    // 等待启动时的剪贴板提示消失，避免它挡住底部控件。
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('image-controls')), findsNothing);
    expect(find.byKey(const ValueKey('image-page-controls')), findsNothing);

    final center = tester.getCenter(find.byType(PageView));
    await tester.tapAt(center);
    await tester.pump();
    expect(find.byKey(const ValueKey('image-controls')), findsOneWidget);
    expect(find.byKey(const ValueKey('image-page-controls')), findsOneWidget);
    expect(find.text('标准'), findsOneWidget);
    expect(find.byKey(const ValueKey('page-0-regular')), findsOneWidget);

    // 点浮层里的按钮不会冒泡成画面点击；不会把控制条隐藏。
    await tester.tap(find.text('标准'));
    await tester.pump();
    expect(find.text('原图'), findsOneWidget);
    expect(find.byKey(const ValueKey('page-0-original')), findsOneWidget);
    expect(find.byKey(const ValueKey('image-controls')), findsOneWidget);

    await tester.tapAt(center);
    await tester.pump();
    expect(find.byKey(const ValueKey('image-controls')), findsNothing);
    expect(find.byKey(const ValueKey('image-page-controls')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('普通图片可从右下角进入全屏并放大', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final controller = await _makeController(
      FakePixivApi(),
      prefs: const {AppController.clipboardKey: true},
    );
    await _pumpApp(tester, controller);
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();

    final page = find.byType(PageView);
    await tester.tapAt(tester.getCenter(page));
    await tester.pump();
    final fullScreenButton = find.byKey(
      const ValueKey('artwork-fullscreen-toggle'),
    );
    expect(fullScreenButton, findsOneWidget);
    await tester.tap(fullScreenButton);
    await tester.pump();
    expect(find.byKey(const ValueKey('artwork-fullscreen')), findsOneWidget);

    final viewer = find.byType(InteractiveViewer).last;
    final transform = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;
    final point = tester.getCenter(viewer);
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(transform.value.getMaxScaleOnAxis(), greaterThan(1.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('普通图片原图就绪前持续显示缩略图和 loading，就绪后直接显示', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final gate = Completer<Uint8List>();
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {
        AppController.clipboardKey: true,
        AppController.defaultOriginalImageKey: true,
      },
      imageFetcher: (uri, headers) async {
        if (uri.path.contains('img-original')) return gate.future;
        return _solidPng(120, 80, 60);
      },
    );
    await tester.pumpWidget(PixivApp(controller: controller));
    await tester.pump();
    await tester.pump();
    final loading = find.byKey(const ValueKey('artwork-page-loading-0'));
    final thumbnail = find.byKey(const ValueKey('artwork-page-thumbnail-0'));
    for (var i = 0; i < 120 && loading.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(loading, findsOneWidget);
    expect(thumbnail, findsOneWidget);
    var lowResVisible = false;
    for (var i = 0; i < 60; i++) {
      final rawImages = tester.widgetList<RawImage>(
        find.descendant(of: thumbnail, matching: find.byType(RawImage)),
      );
      if (rawImages.any((image) => image.image != null)) {
        lowResVisible = true;
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(lowResVisible, isTrue);
    expect(loading, findsOneWidget);
    expect(find.byKey(const ValueKey('artwork-page-image-0')), findsOneWidget);

    gate.complete(_solidPng(20, 120, 210));
    for (var i = 0; i < 200 && loading.evaluate().isNotEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(loading, findsNothing);
    expect(thumbnail, findsNothing);
    expect(find.byKey(const ValueKey('artwork-page-image-0')), findsOneWidget);
    final primaryImages = tester.widgetList<RawImage>(
      find.descendant(
        of: find.byKey(const ValueKey('artwork-page-image-0')),
        matching: find.byType(RawImage),
      ),
    );
    expect(primaryImages.any((image) => image.image != null), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('普通图片可保存为文件，鼠标右键菜单可以复制图片', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final bytes = _solidPng(12, 34, 56);
    final writer = _MemoryImageClipboardWriter();
    final directory = Directory.systemTemp.createTempSync('tr_image_save_');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final savePath = '${directory.path}/saved.png';
    String? savedName;
    String? savedExtension;
    final exporter = ArtworkImageExporter(
      clipboard: writer,
      savePicker:
          ({
            required String fileName,
            required String mimeType,
            required String extension,
          }) async {
            savedName = fileName;
            savedExtension = extension;
            return savePath;
          },
    );
    final controller = await _makeController(
      FakePixivApi(),
      prefs: const {AppController.clipboardKey: true},
      imageFetcher: (uri, headers) async => bytes,
      imageExporter: exporter,
    );
    await tester.pumpWidget(PixivApp(controller: controller));
    await tester.pump();
    for (var i = 0; i < 120 && find.byType(PageView).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.byType(PageView), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pump(const Duration(milliseconds: 100));
    final center = tester.getCenter(find.byType(PageView));
    await tester.tapAt(center);
    await tester.pump();
    expect(find.byKey(const ValueKey('image-actions')), findsOneWidget);

    await tester.tap(find.byTooltip('保存图片…'));
    for (
      var i = 0;
      i < 120 && find.textContaining('图片已保存：').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.textContaining('图片已保存：'), findsOneWidget);
    expect(File(savePath).existsSync(), isTrue);
    expect(File(savePath).readAsBytesSync(), bytes);
    expect(savedExtension, 'png');
    expect(savedName, endsWith('_p1.png'));

    final secondary = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await secondary.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('复制图片'), findsOneWidget);
    expect(_imageMenuOrigin(tester), offsetMoreOrLessEquals(center));
    await tester.tap(find.text('复制图片'));
    for (
      var i = 0;
      i < 120 && find.textContaining('图片已复制到剪贴板').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.textContaining('图片已复制到剪贴板'), findsOneWidget);
    expect(writer.writes, hasLength(1));
    expect(writer.writes.single, bytes);
    expect(writer.names.single, endsWith('_p1.png'));
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('窄屏详情页滚动前后，图片菜单都在长按处打开', (tester) async {
    _setSurface(tester, const Size(390, 700));
    final controller = await _makeController(FakePixivApi());
    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          theme: trTheme(),
          home: const ArtworkPage(artworkId: '1001'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final viewer = find.byType(PageView);
    final point = tester.getTopLeft(viewer) + const Offset(90, 150);
    await tester.longPressAt(point);
    await tester.pumpAndSettle();
    expect(_imageMenuOrigin(tester), offsetMoreOrLessEquals(point));
    expect(find.text('复制图片'), findsNothing);

    await tester.tapAt(point - const Offset(24, 24));
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsNothing);
    final before = tester.getTopLeft(viewer);
    await tester.dragFrom(
      tester.getBottomLeft(viewer) + const Offset(40, 50),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(viewer).dy, lessThan(before.dy));
    final next = tester.getTopLeft(viewer) + const Offset(120, 230);
    await tester.longPressAt(next);
    await tester.pumpAndSettle();
    expect(_imageMenuOrigin(tester), offsetMoreOrLessEquals(next));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('普通图片预览页可用鼠标拖动左右翻页', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final controller = await _makeController(
      FakePixivApi(),
      prefs: const {AppController.clipboardKey: true},
      imageFetcher: (uri, headers) async => _solidPng(20, 40, 60),
    );
    await tester.pumpWidget(PixivApp(controller: controller));
    await tester.pump();
    for (var i = 0; i < 120 && find.byType(PageView).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.byType(PageView), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pump(const Duration(milliseconds: 100));
    final pageController = tester
        .widget<PageView>(find.byType(PageView))
        .controller!;
    expect(pageController.page, closeTo(0, 0.01));
    final center = tester.getCenter(find.byType(PageView));
    final gesture = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(-70, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    for (var i = 0; i < 80 && (pageController.page ?? 0) < 0.95; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(pageController.page, closeTo(1, 0.05));
    expect(tester.takeException(), isNull);
  });

  testWidgets('动图在 zip 尚未下载完时就开始实时播放，完整后开放导出', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    _mockClipboardText('https://www.pixiv.net/artworks/1001');
    final zip = _zipUgoiraFrames([
      _solidPng(230, 30, 40),
      _solidPng(30, 80, 230),
    ]);
    final api = FakePixivApi(ugoira: true)
      ..downloadable = zip
      ..downloadChunkSize = 16
      ..downloadChunkDelay = const Duration(milliseconds: 5);
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: true},
    );
    await tester.pumpWidget(PixivApp(controller: controller));
    await tester.pump();
    await tester.pump();

    var sawPartialFrame = false;
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 5));
      if (find.byKey(const ValueKey('ugoira-frame')).evaluate().isNotEmpty) {
        sawPartialFrame = true;
        break;
      }
    }
    expect(sawPartialFrame, isTrue);
    expect(api.downloadFinished, isFalse, reason: '第一帧就绪时，zip 剩余分块应该还没有下载完成。');
    expect(find.text('1/2 帧'), findsOneWidget);

    for (var i = 0; i < 600 && !api.downloadFinished; i++) {
      await tester.pump(const Duration(milliseconds: 5));
    }
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 5));
      if (api.downloadFinished &&
          find.textContaining('2 帧 ·').evaluate().isNotEmpty) {
        break;
      }
    }
    expect(api.downloadFinished, isTrue);
    expect(find.text('1/2 帧'), findsNothing);
    expect(find.textContaining('2 帧 ·'), findsOneWidget);
    final exportButton = tester.widget<TrButton>(
      find.widgetWithText(TrButton, '导出 / 转发动图'),
    );
    expect(exportButton.onPressed, isNotNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('代理设置拆分协议、IP、端口，并支持测试后再保存', (tester) async {
    _setSurface(tester, const Size(1280, 1050));
    final api = FakePixivApi();
    final tested = <String?>[];
    final controller = await _makeController(
      api,
      prefs: const {
        AppController.clipboardKey: false,
        AppController.proxyKey: '',
      },
      proxyTester: (url) async {
        tested.add(url);
        return const ProxyTestResult(
          ok: true,
          latencyMs: 32,
          statusCode: 200,
          message: '连接成功 · 32 ms · pixiv 响应正常',
        );
      },
    );
    await _pumpApp(tester, controller);
    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('浏览与链接'));
    await tester.tap(find.text('浏览与链接'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('代理连接'));
    await tester.pumpAndSettle();
    final hostField = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is TrInput && widget.label == 'IP / 主机',
      ),
      matching: find.byType(TextField),
    );
    final portField = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is TrInput && widget.label == '端口',
      ),
      matching: find.byType(TextField),
    );
    expect(hostField, findsOneWidget);
    expect(portField, findsOneWidget);
    await tester.enterText(hostField, '127.0.0.1');
    await tester.enterText(portField, '7897');

    await tester.ensureVisible(find.text('测试连接'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试连接'));
    await tester.pumpAndSettle();
    expect(tested, ['http://127.0.0.1:7897']);
    expect(find.textContaining('尚未保存'), findsOneWidget);
    expect(controller.proxyUrl, isNull);

    await tester.tap(find.text('SOCKS5'));
    await tester.pumpAndSettle();
    await tester.enterText(portField, '7890');
    await tester.ensureVisible(find.text('保存并应用'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存并应用'));
    await tester.pumpAndSettle();
    expect(controller.proxyUrl, 'socks5://127.0.0.1:7890');
    expect(api.proxyUrl, 'socks5://127.0.0.1:7890');
    expect(find.textContaining('已生效：socks5://127.0.0.1:7890'), findsOneWidget);
  });

  testWidgets('设置页配置缓存文件夹与大小上限并迁移、清理缓存', (tester) async {
    _setSurface(tester, const Size(1280, 1050));
    final cache = _TestCache();
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
      cache: cache,
      directoryPicker: () async => r'D:\MovedCache',
    );
    await _pumpApp(tester, controller);
    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('缓存'));
    await tester.tap(find.text('缓存'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('缓存文件夹'));
    await tester.pumpAndSettle();
    expect(find.text('缓存文件夹'), findsOneWidget);
    expect(find.text(r'C:\MockCache'), findsOneWidget);
    expect(find.textContaining('图片上限 不限 · 动图上限 不限'), findsOneWidget);
    expect(find.text('打开文件夹'), findsOneWidget);
    expect(find.text('更改文件夹'), findsOneWidget);

    Finder fieldFor(String label) => find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is TrInput && widget.label == label,
      ),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(find.text('缓存大小上限'));
    await tester.pumpAndSettle();
    await tester.enterText(fieldFor('图片上限 (MB)'), '2');
    await tester.enterText(fieldFor('动图上限 (MB)'), '3');
    await tester.ensureVisible(find.text('应用上限'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用上限'));
    await tester.pumpAndSettle();
    expect(cache.imageLimit, 2 * 1024 * 1024);
    expect(cache.ugoiraLimit, 3 * 1024 * 1024);
    expect(controller.prefs.getInt(AppController.cacheImageLimitKey), 2);
    expect(controller.prefs.getInt(AppController.cacheUgoiraLimitKey), 3);
    expect(find.textContaining('图片上限 2 MB · 动图上限 3 MB'), findsOneWidget);

    await tester.ensureVisible(find.text('更改文件夹'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更改文件夹'));
    await tester.pumpAndSettle();
    expect(find.text('更改缓存文件夹？'), findsOneWidget);
    await tester.tap(find.text('迁移并切换'));
    await tester.pumpAndSettle();
    expect(cache.directory!.path, r'D:\MovedCache');
    expect(
      controller.prefs.getString(AppController.cacheDirectoryKey),
      r'D:\MovedCache',
    );
    expect(find.text(r'D:\MovedCache'), findsOneWidget);

    expect(find.text('图片缓存'), findsOneWidget);
    expect(find.text('动图缓存'), findsOneWidget);
    expect(find.text('缩略图与原图 · 1 个文件'), findsOneWidget);
    expect(find.text('Ugoira 帧包 · 1 个文件'), findsOneWidget);
    final clearAll = find.text('全部清理');
    await tester.ensureVisible(clearAll);
    await tester.pumpAndSettle();
    await tester.tap(clearAll);
    await tester.pumpAndSettle();

    final stats = await cache.stats();
    expect(stats.totalFiles, 0);
    expect(find.textContaining('共占用 0 B'), findsOneWidget);
  });

  testWidgets('设置页可配置更新频率、自动下载并检查更新', (tester) async {
    _setSurface(tester, const Size(1280, 1200));
    var checks = 0;
    var downloads = 0;
    var extracts = 0;
    final checkResult = AppUpdateCheckResult(
      currentVersion: appVersion,
      latestVersion: '1.0.1',
      hasUpdate: true,
      info: const AppUpdateInfo(
        version: '1.0.1',
        downloadUrl: 'https://example.com/TR-Pixiv-1.0.1-windows-x64.zip',
        releaseUrl: 'https://example.com/releases/1.0.1',
        notes: '修复与改进',
      ),
    );
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
      updateChecker: () async {
        checks++;
        return checkResult;
      },
      updateDownloader: (info, onProgress) async {
        downloads++;
        onProgress(64, 100);
        onProgress(100, 100);
        return r'C:\Temp\TR-Pixiv-1.0.1-windows-x64.zip';
      },
      updateExtractor: (info, archivePath) async {
        extracts++;
        expect(archivePath, r'C:\Temp\TR-Pixiv-1.0.1-windows-x64.zip');
        return r'C:\Temp\TR-Pixiv-1.0.1-windows-x64';
      },
    );
    await _pumpApp(tester, controller);
    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('更新'));
    await tester.tap(find.text('更新'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('更新检查频率'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('自动下载更新'));
    await tester.pumpAndSettle();
    final updateRow = find.ancestor(
      of: find.text('自动下载更新'),
      matching: find.byType(TrMenuRow),
    );
    await tester.tap(
      find.descendant(of: updateRow, matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(controller.autoDownloadUpdates, isTrue);
    expect(
      controller.prefs.getBool(AppController.autoDownloadUpdatesKey),
      isTrue,
    );

    await tester.ensureVisible(find.text('每周'));
    await tester.tap(find.text('每周'));
    await tester.pumpAndSettle();
    expect(controller.updateCheckFrequency, UpdateCheckFrequency.weekly);
    expect(
      controller.prefs.getString(AppController.updateCheckFrequencyKey),
      'weekly',
    );

    await tester.ensureVisible(find.text('检查更新'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();
    expect(checks, 1);
    expect(downloads, 1);
    expect(extracts, 1);
    expect(controller.updateResult?.hasUpdate, isTrue);
    expect(
      controller.downloadedUpdatePath,
      r'C:\Temp\TR-Pixiv-1.0.1-windows-x64.zip',
    );
    expect(
      controller.extractedUpdatePath,
      r'C:\Temp\TR-Pixiv-1.0.1-windows-x64',
    );
    expect(find.textContaining('发现新版本 1.0.1'), findsWidgets);
    expect(find.textContaining('更新包已下载并自动解压'), findsOneWidget);
    expect(find.text('打开解压后的文件夹'), findsOneWidget);
    if (defaultTargetPlatform == TargetPlatform.android) {
      expect(find.text('打开更新包文件夹'), findsNothing);
      expect(find.text('安装更新'), findsOneWidget);
    } else {
      expect(find.text('打开更新包文件夹'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('应用文字改用 TrText，随明暗主题的底色自动切换对比色', (tester) async {
    for (final dark in const [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: trTheme(dark: dark),
          home: Scaffold(
            body: Center(
              child: TagPill(label: '自动对比标签', onTap: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final soft = dark ? const Color(0xff2b2b2b) : const Color(0xfff1f1f1);
      final label = tester.widget<Text>(find.text('自动对比标签'));
      expect(label.style?.color, readableOn(soft));
    }
  });

  testWidgets('作品瀑布流使用框架的 TrMasonrySliver 重排动画，卡片按画幅变高', (tester) async {
    _setSurface(tester, const Size(1280, 960));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await _pumpApp(tester, controller);
    expect(find.byType(TrMasonrySliver), findsWidgets);
    expect(
      tester
          .widget<TrMasonrySliver>(find.byType(TrMasonrySliver).first)
          .animation,
      TrMasonryAnimation.reflow,
    );

    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          theme: trTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 200,
                    child: ArtworkCard(
                      key: const ValueKey('tall-card'),
                      artwork: sampleArtwork(
                        id: 'tall',
                        width: 1200,
                        height: 1800,
                      ),
                      onTap: () {},
                    ),
                  ),
                  SizedBox(
                    width: 200,
                    child: ArtworkCard(
                      key: const ValueKey('wide-card'),
                      artwork: sampleArtwork(
                        id: 'wide',
                        width: 1400,
                        height: 800,
                      ),
                      onTap: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final tallHeight = tester
        .getSize(find.byKey(const ValueKey('tall-card')))
        .height;
    final wideHeight = tester
        .getSize(find.byKey(const ValueKey('wide-card')))
        .height;
    expect(tallHeight, greaterThan(wideHeight));

    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          theme: trTheme(),
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                ArtworkMasonrySliver(
                  items: [
                    sampleArtwork(id: 'tall', width: 1200, height: 1800),
                    sampleArtwork(id: 'wide', width: 1400, height: 800),
                    sampleArtwork(id: 'mid', width: 1000, height: 1000),
                  ],
                  onOpen: (_) {},
                  minWidth: 120,
                  maxColumns: 3,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TrMasonrySliver), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Windows 自绘窗口栏替代原生标题栏，并保留三个窗口控制', (tester) async {
    expect(pixivLoginUrl, 'https://accounts.pixiv.net/login');
    _setSurface(tester, const Size(1280, 960));
    final api = FakePixivApi();
    final controller = await _makeController(
      api,
      prefs: const {AppController.clipboardKey: false},
    );
    await tester.pumpWidget(
      PixivApp(controller: controller, showWindowChrome: true),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(AppWindowChrome), findsOneWidget);
    expect(find.byTooltip('最小化'), findsOneWidget);
    expect(find.byTooltip('最大化'), findsOneWidget);
    expect(find.byTooltip('关闭'), findsOneWidget);
    expect(find.text('TR Pixiv'), findsOneWidget);
    // 自绘标题栏出现后，侧栏不再重复显示大号品牌头。
    expect(find.text('专注看图与发现'), findsNothing);
    await tester.tap(find.byTooltip('最小化'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '动图导出共用设置，生成后操作按钮保持单行',
    (tester) async {
      final desktop = defaultTargetPlatform == TargetPlatform.windows;
      _setSurface(tester, switch (defaultTargetPlatform) {
        TargetPlatform.windows => const Size(960, 860),
        TargetPlatform.android => const Size(320, 720),
        _ => const Size(360, 720),
      });
      if (defaultTargetPlatform == TargetPlatform.android) {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      String? saveName;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/file_selector'),
        (call) async {
          if (call.method == 'getSavePath') {
            saveName = call.arguments['suggestedName'] as String;
          }
          return null;
        },
      );
      final red = _solidPng(220, 50, 60);
      final blue = _solidPng(40, 100, 220);
      final package = UgoiraPackage(
        artworkId: '1001',
        frames: [
          UgoiraFrame(bytes: red, delayMs: 120),
          UgoiraFrame(bytes: blue, delayMs: 80),
        ],
        width: 12,
        height: 8,
      );
      final webp = encodeUgoiraAnimation(
        UgoiraEncodeRequest(
          frames: [red, blue],
          delaysMs: const [120, 80],
          format: UgoiraOutputFormat.webp,
          quality: 82,
        ),
      );
      final clipboard = _FakeClipboardWriter();
      final exporter = _FakeExporter(webp: webp, clipboard: clipboard);

      await tester.pumpWidget(
        MaterialApp(
          theme: trTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TrButton(
                  '打开导出面板',
                  onPressed: () => showUgoiraExportSheet(
                    context,
                    artwork: sampleArtwork(ugoira: true),
                    package: package,
                    exporter: exporter,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开导出面板'));
      await tester.pumpAndSettle();
      expect(find.text('导出动图'), findsOneWidget);
      expect(find.text('2 帧'), findsOneWidget);
      expect(find.text('WebP'), findsOneWidget);

      Future<void> selectOption(String current, String next) async {
        await tester.tap(find.text(current));
        await tester.pumpAndSettle();
        await tester.tap(find.text(next));
        await tester.pumpAndSettle();
      }

      void expectSingleLine(String label) {
        final text = tester.renderObject<RenderParagraph>(find.text(label));
        final boxes = text.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: label.length),
        );
        expect(
          boxes.map((box) => box.top).toSet(),
          hasLength(1),
          reason: label,
        );
      }

      await selectOption('100%', '50%');
      await selectOption('原始帧率', '24 FPS');
      expectSingleLine('转换');
      await tester.tap(find.text('转换'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();

      expect(exporter.webpSettings, (0.5, 24));
      expect(clipboard.fileName, isNull);
      expect(clipboard.bytes, isNull);
      expect(find.textContaining('已转换'), findsOneWidget);
      expectSingleLine('转发');
      if (desktop) expectSingleLine('复制');
      expectSingleLine('保存');

      await tester.tap(find.text('GIF'));
      await tester.pumpAndSettle();
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('24 FPS'), findsOneWidget);
      expectSingleLine('转换');
      await tester.tap(find.text('转换'));
      await tester.pumpAndSettle();
      expect(exporter.gifSettings, (0.5, 24));
      expectSingleLine('转发');
      if (desktop) expectSingleLine('复制');
      expect(saveName, isNull);
      expect(find.text('保存'), findsOneWidget);
      await tester.ensureVisible(find.text('保存'));
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(saveName, '星海の少女_1001.gif');
      await tester.ensureVisible(find.text('转发'));
      await tester.tap(find.text('转发'));
      await tester.pumpAndSettle();
      expect(exporter.sharedFileName, '星海の少女_1001.gif');
      expect(exporter.sharedMimeType, 'image/gif');
      await selectOption('24 FPS', '15 FPS');
      expect(find.text('转换'), findsOneWidget);
      await tester.tap(find.text('WebP'));
      await tester.pumpAndSettle();
      expect(find.text('15 FPS'), findsOneWidget);
      expect(find.text('转换'), findsOneWidget);
      expect(find.text('保存'), findsNothing);
      expect(tester.takeException(), isNull);

      // 动图预览会持续播放，测试结束前换掉树以释放计时器和图片。
      await tester.pumpWidget(const SizedBox());
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}

Uint8List _solidPng(int red, int green, int blue) {
  final image = img.Image(width: 12, height: 8);
  img.fill(image, color: img.ColorRgb8(red, green, blue));
  return Uint8List.fromList(img.encodePng(image));
}

Uint8List _zipUgoiraFrames(List<Uint8List> frames) {
  final archive = Archive();
  for (var i = 0; i < frames.length; i++) {
    archive.addFile(
      ArchiveFile.bytes('${i.toString().padLeft(6, '0')}.jpg', frames[i]),
    );
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// 控制条里的帧计数文本，形如 `2 / 2`（速度标签 `1×` 不含 ` / `）。
String _ugoiraFrameCounter(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('ugoira-controls')),
        matching: find.textContaining(' / '),
      ),
    )
    .data!;

class _FakeClipboardWriter implements WebpClipboardWriter {
  Uint8List? bytes;
  String? fileName;

  @override
  Future<void> write(Uint8List bytes, {required String fileName}) async {
    this.bytes = bytes;
    this.fileName = fileName;
  }
}

class _FakeExporter extends UgoiraExporter {
  _FakeExporter({required this.webp, required super.clipboard});

  final Uint8List webp;
  (double, int?)? webpSettings;
  (double, int?)? gifSettings;
  String? sharedFileName;
  String? sharedMimeType;

  @override
  Future<Uint8List> encodeWebpWithSettings(
    UgoiraPackage package, {
    int quality = 82,
    double scale = 1,
    int? frameRate,
  }) async {
    webpSettings = (scale, frameRate);
    return webp;
  }

  @override
  Future<Uint8List> encodeGif(
    UgoiraPackage package, {
    double scale = 1,
    int? frameRate,
  }) async {
    gifSettings = (scale, frameRate);
    return img.encodeGif(img.Image(width: 6, height: 4));
  }

  @override
  Future<void> shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mimeType,
  }) async {
    sharedFileName = fileName;
    sharedMimeType = mimeType;
  }

  @override
  Future<void> copyBytes(Uint8List bytes, {required String fileName}) async {
    await clipboard.write(bytes, fileName: fileName);
  }
}

/// 不走真实文件 IO 的缓存替身，让 Widget 测试可以验证缓存管理界面。
class _MemoryImageClipboardWriter implements ImageClipboardWriter {
  final List<Uint8List> writes = [];
  final List<String> names = [];

  @override
  Future<void> write(Uint8List bytes, {required String fileName}) async {
    writes.add(bytes);
    names.add(fileName);
  }
}

class _TestCache implements PixivCache {
  CacheStats _stats = const CacheStats(
    imageBytes: 1024,
    imageFiles: 1,
    ugoiraBytes: 2048,
    ugoiraFiles: 1,
  );
  int _imageLimit = 0;
  int _ugoiraLimit = 0;
  Directory _directory = Directory(r'C:\MockCache');

  @override
  bool get enabled => true;

  @override
  Directory? get directory => _directory;

  @override
  int get imageLimit => _imageLimit;

  @override
  int get ugoiraLimit => _ugoiraLimit;

  @override
  void setLimits({required int imageLimit, required int ugoiraLimit}) {
    _imageLimit = imageLimit;
    _ugoiraLimit = ugoiraLimit;
  }

  @override
  Future<void> useDirectory(Directory directory) async {
    _directory = directory;
  }

  @override
  Future<CacheMigrationResult> relocate(Directory destination) async {
    _directory = destination;
    return CacheMigrationResult(
      files: _stats.totalFiles,
      bytes: _stats.totalBytes,
      changed: true,
    );
  }

  @override
  Future<CacheStats> stats() async => _stats;

  @override
  Future<void> clearImages() async {
    _stats = CacheStats(
      imageFiles: 0,
      imageBytes: 0,
      ugoiraFiles: _stats.ugoiraFiles,
      ugoiraBytes: _stats.ugoiraBytes,
    );
  }

  @override
  Future<void> clearUgoira() async {
    _stats = CacheStats(
      imageFiles: _stats.imageFiles,
      imageBytes: _stats.imageBytes,
    );
  }

  @override
  Future<void> clearAll() async {
    _stats = CacheStats.empty;
  }

  @override
  Future<void> prune() async {}

  @override
  Future<Uint8List?> readImage(String url) async => null;

  @override
  Future<bool> hasImage(String url) async => false;

  @override
  Future<bool> writeImage(String url, Uint8List bytes) async => true;

  @override
  Future<Uint8List?> readUgoira(String artworkId, UgoiraMeta meta) async =>
      null;

  @override
  Future<bool> writeUgoira(
    String artworkId,
    UgoiraMeta meta,
    Uint8List zipBytes,
  ) async => true;
}
