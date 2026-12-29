import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tr_pixiv/app.dart';
import 'package:tr_pixiv/core/controllers/app_controller.dart';
import 'package:tr_pixiv/core/services/credential_store.dart';
import 'package:tr_pixiv/data/models.dart';
import 'package:tr_pixiv/data/pixiv_cache.dart';
import 'package:tr_pixiv/data/pixiv_client.dart';
import 'package:tr_pixiv/data/ugoira_exporter.dart';
import 'package:tr_pixiv/ui/pages/author_page.dart';

/// 离线界面快照测试，仅用于生成 `docs/screenshots/`。
///
/// 运行：flutter test --update-goldens tool/screenshots.dart
/// 图片和作品信息均为演示数据；不会连接 pixiv。
const _shots = '../docs/screenshots';
const _goldenBase = 'https://i.pximg.net/golden';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final world = _DemoWorld.create();

  setUpAll(() async {
    await _loadFonts();
  });

  testWidgets('desktop discover light', (tester) async {
    await _setSurface(tester, const Size(1440, 1080));
    await _mount(tester, world, showChrome: true);
    await _golden(tester, 'discover-light.png');
  });

  testWidgets('desktop discover dark', (tester) async {
    await _setSurface(tester, const Size(1440, 1080));
    await _mount(
      tester,
      world,
      extraPrefs: const {AppController.themeKey: 'dark'},
      showChrome: true,
    );
    await _golden(tester, 'discover-dark.png');
  });

  testWidgets('search landing and autocomplete', (tester) async {
    await _setSurface(tester, const Size(1440, 1120));
    await _mount(tester, world, showChrome: true);
    await tester.tap(find.text('搜索').first);
    await tester.pumpAndSettle();
    await _golden(tester, 'search-landing.png');

    await tester.enterText(find.byType(TextField), '星');
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pumpAndSettle();
    await _golden(tester, 'search-autocomplete.png');

    await tester.tap(find.byKey(const ValueKey('tag-option-星空')));
    await tester.pumpAndSettle();
    await _golden(tester, 'search-results.png');
  });

  testWidgets('artwork detail desktop', (tester) async {
    await _setSurface(tester, const Size(1440, 1020));
    await _mount(tester, world, showChrome: true);
    await tester.tap(find.byKey(const ValueKey('discover-artwork-9001')));
    await tester.pumpAndSettle();
    await _golden(tester, 'artwork-detail.png');
  });

  testWidgets('following feed desktop', (tester) async {
    await _setSurface(tester, const Size(1440, 1080));
    await _mount(tester, world, showChrome: true, signedIn: true);
    await tester.tap(find.text('关注').first);
    await tester.pumpAndSettle();
    await _golden(tester, 'following-light.png');
  });

  testWidgets('author profile desktop', (tester) async {
    await _setSurface(tester, const Size(1440, 1080));
    await _mount(tester, world, showChrome: true, signedIn: true);
    openAuthorPage(
      tester.element(find.byKey(const ValueKey('discover-artwork-9001'))),
      authorId: '8001',
      authorName: '灯野',
    );
    await tester.pumpAndSettle();
    await _golden(tester, 'author-profile.png');
  });

  testWidgets('settings proxy and cache desktop', (tester) async {
    await _setSurface(tester, const Size(1440, 1080));
    await _mount(tester, world, showChrome: true, cache: _ShotCache());
    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('浏览与链接'));
    await tester.tap(find.text('浏览与链接'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('代理连接'));
    await tester.pumpAndSettle();
    await _golden(tester, 'settings-proxy.png');
    await tester.ensureVisible(find.text('浏览与链接'));
    await tester.tap(find.text('浏览与链接'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('缓存'));
    await tester.tap(find.text('缓存'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('缓存文件夹'));
    await tester.pumpAndSettle();
    await _golden(tester, 'settings-cache.png');
    await tester.ensureVisible(find.text('缓存'));
    await tester.tap(find.text('缓存'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('更新'));
    await tester.tap(find.text('更新'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('更新检查频率'));
    await tester.pumpAndSettle();
    await _golden(tester, 'settings-update.png');
  });

  testWidgets('mobile discover, search and settings', (tester) async {
    await _setSurface(tester, const Size(390, 844));
    await _mount(tester, world);
    await _golden(tester, 'mobile-discover.png');

    await tester.tap(find.text('搜索').last);
    await tester.pumpAndSettle();
    await _golden(tester, 'mobile-search.png');

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    await _golden(tester, 'mobile-settings.png');
  });

  testWidgets('mobile discover dark', (tester) async {
    await _setSurface(tester, const Size(390, 844));
    await _mount(
      tester,
      world,
      extraPrefs: const {AppController.themeKey: 'dark'},
    );
    await _golden(tester, 'mobile-discover-dark.png');
  });
}

Future<void> _setSurface(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<AppController> _mount(
  WidgetTester tester,
  _DemoWorld world, {
  Map<String, Object> extraPrefs = const {},
  bool showChrome = false,
  bool signedIn = false,
  PixivCache? cache,
}) async {
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({
    AppController.clipboardKey: false,
    AppController.proxyKey: '',
    ...extraPrefs,
  });
  final prefs = await SharedPreferences.getInstance();
  final controller = AppController(
    api: world.api,
    credentials: MemoryCredentialStore(),
    prefs: prefs,
    exporter: UgoiraExporter(),
    cache: cache,
  );
  await controller.initialize();
  if (signedIn) {
    await controller.connectSession('12345678_abcdef1234');
  }
  addTearDown(controller.dispose);
  // Widget 测试会在每个用例前清空图片缓存，因此在挂载前重新填充离线图片。
  await tester.runAsync(() => _seedImages(world, controller));
  await tester.pumpWidget(
    PixivApp(controller: controller, showWindowChrome: showChrome),
  );
  await tester.pump();
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _golden(WidgetTester tester, String name) async {
  await tester.pump();
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('$_shots/$name'),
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
  // 包内字体的注册名带包前缀；IconData(fontPackage:) 会按这个名称查找。
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
    ..addFont(
      rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
    );
  await lucide.load();
}

Future<void> _seedImages(_DemoWorld world, AppController controller) async {
  final cache = PaintingBinding.instance.imageCache;
  cache.clear();
  cache.clearLiveImages();
  for (var i = 1; i <= 8; i++) {
    final path = 'tool/fixtures/art_${i.toString().padLeft(2, '0')}.jpg';
    final service = PixivCacheImage(
      '$_goldenBase/art_${i.toString().padLeft(2, '0')}.jpg',
      imageService: controller.imageService,
    );
    final resized = ResizeImage(service, width: 560);
    // ResizeImage 的实际缓存键是内部 ResizeImageKey，不是 provider 本身。
    final key = await resized.obtainKey(ImageConfiguration.empty);
    final image = await _decodeFile(path);
    cache.putIfAbsent(
      key,
      () => OneFrameImageStreamCompleter(
        SynchronousFuture(ImageInfo(image: image)),
      ),
    );
  }
  for (final name in const [
    'page_01_a_regular.jpg',
    'page_01_a.jpg',
    'page_01_b_regular.jpg',
    'page_01_b.jpg',
  ]) {
    final fixture = name.contains('_b')
        ? 'tool/fixtures/page_01_b.jpg'
        : 'tool/fixtures/page_01_a.jpg';
    final service = PixivCacheImage(
      '$_goldenBase/$name',
      imageService: controller.imageService,
    );
    final key = await service.obtainKey(ImageConfiguration.empty);
    final image = await _decodeFile(fixture);
    cache.putIfAbsent(
      key,
      () => OneFrameImageStreamCompleter(
        SynchronousFuture(ImageInfo(image: image)),
      ),
    );
  }
}

Future<ui.Image> _decodeFile(String path) async {
  final bytes = await File(path).readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  return frame.image;
}

class _DemoInfo {
  const _DemoInfo(
    this.title,
    this.author,
    this.type,
    this.pageCount,
    this.bookmarks,
    this.views,
    this.tags,
    this.date,
    this.caption,
  );

  final String title;
  final String author;
  final ArtworkType type;
  final int pageCount;
  final int bookmarks;
  final int views;
  final List<String> tags;
  final DateTime date;
  final String caption;
}

class _DemoWorld {
  _DemoWorld(this.artworks, this.api);

  factory _DemoWorld.create() {
    final infos = <_DemoInfo>[
      _DemoInfo(
        '星海の少女',
        '灯野',
        ArtworkType.illustration,
        2,
        12800,
        156000,
        ['オリジナル', '星空', '少女'],
        DateTime(2026, 12, 20),
        '静かな夜。星の海を漂う少女と、遠い灯台の光。\n\n2026.12 オリジナル作品。\n光と影、透明感のある夜空を意識して描きました。',
      ),
      _DemoInfo(
        '朝焼けの街',
        '朝凪',
        ArtworkType.illustration,
        1,
        9800,
        87000,
        ['風景', '夕暮れ', 'オリジナル'],
        DateTime(2026, 12, 19),
        '眠らない街にも、朝は等しく訪れる。',
      ),
      _DemoInfo(
        '深海の光',
        '深海',
        ArtworkType.ugoira,
        1,
        15600,
        230000,
        ['海', '幻想', '光と影'],
        DateTime(2026, 12, 18),
        '水中に差し込む光の筋を、ゆっくりと揺れる動きで。',
      ),
      _DemoInfo(
        '森の息吹',
        '森川こもれび',
        ArtworkType.illustration,
        1,
        6400,
        52000,
        ['風景', '森', '癒し'],
        DateTime(2026, 12, 18),
        '朝もやの向こうで、木々が静かに息をする。',
      ),
      _DemoInfo(
        '花と余白',
        '花音',
        ArtworkType.illustration,
        3,
        11200,
        121000,
        ['花', '少女', '透明感'],
        DateTime(2026, 12, 17),
        '余白まで春の匂いがするように。三枚組の作品です。',
      ),
      _DemoInfo(
        '冬の記憶',
        '白瀬',
        ArtworkType.illustration,
        1,
        4300,
        39000,
        ['冬', '風景', 'ノスタルジック'],
        DateTime(2026, 12, 17),
        '遠い日の雪景色を、記憶の色のままに。',
      ),
      _DemoInfo(
        '夜明けの列車',
        '夜汽車',
        ArtworkType.illustration,
        1,
        7600,
        64000,
        ['鉄道', '夕暮れ', '夜景'],
        DateTime(2026, 12, 16),
        '始発を待つホームの、青と橙のあいだ。',
      ),
      _DemoInfo(
        '金色の午後',
        '陽だまり',
        ArtworkType.illustration,
        1,
        5900,
        48000,
        ['風景', '空', '癒し'],
        DateTime(2026, 12, 16),
        '丘の向こうへ、ゆっくりと沈む太陽。',
      ),
    ];
    const demoHeights = [900, 620, 880, 1020, 700, 840, 960, 780];
    final artworks = <Artwork>[];
    for (var i = 0; i < infos.length; i++) {
      final index = i + 1;
      final info = infos[i];
      artworks.add(
        Artwork(
          id: '${9000 + index}',
          title: info.title,
          authorId: '${8000 + index}',
          authorName: info.author,
          thumbnailUrl:
              '$_goldenBase/art_${index.toString().padLeft(2, '0')}.jpg',
          authorAvatarUrl: '',
          type: info.type,
          tags: info.tags,
          width: 720,
          height: demoHeights[i],
          pageCount: info.pageCount,
          bookmarkCount: info.bookmarks,
          viewCount: info.views,
          likeCount: (info.bookmarks * 0.36).round(),
          commentCount: 24 + index * 3,
          description: info.caption,
          createDate: info.date,
        ),
      );
    }
    final tagsByArtwork = <String, List<ArtworkTag>>{};
    for (var i = 0; i < artworks.length; i++) {
      tagsByArtwork[artworks[i].id] = [
        for (final tag in infos[i].tags)
          ArtworkTag(name: tag, translation: _tagTranslations[tag]),
      ];
    }
    final pageA = ArtworkPageImage(
      width: 900,
      height: 1125,
      urls: const {
        'regular': '$_goldenBase/page_01_a_regular.jpg',
        'original': '$_goldenBase/page_01_a.jpg',
      },
    );
    final pageB = ArtworkPageImage(
      width: 900,
      height: 1125,
      urls: const {
        'regular': '$_goldenBase/page_01_b_regular.jpg',
        'original': '$_goldenBase/page_01_b.jpg',
      },
    );
    final first = artworks.first;
    final details = <String, ArtworkDetail>{
      first.id: ArtworkDetail(
        artwork: first,
        tags: tagsByArtwork[first.id]!,
        caption: infos.first.caption,
        originalUrl: pageA.original,
        regularUrl: pageA.regular,
      ),
    };
    final pages = <String, List<ArtworkPageImage>>{
      first.id: [pageA, pageB],
    };
    return _DemoWorld(
      artworks,
      _DemoApi(artworks, details, pages, tagsByArtwork, infos),
    );
  }

  final List<Artwork> artworks;
  final _DemoApi api;
}

const _tagTranslations = <String, String>{
  'オリジナル': '原创',
  '星空': '星空',
  '少女': '少女',
  '風景': '风景',
  '夕暮れ': '黄昏',
  '幻想': '幻想',
  '海': '海',
  '光と影': '光影',
  '森': '森林',
  '癒し': '治愈',
  '花': '花',
  '透明感': '透明感',
  '冬': '冬天',
  'ノスタルジック': '怀旧',
  '鉄道': '铁道',
  '夜景': '夜景',
  '空': '天空',
};

class _DemoApi implements PixivApi {
  _DemoApi(this.artworks, this.details, this.pages, this.tags, this.infos);

  final List<Artwork> artworks;
  final Map<String, ArtworkDetail> details;
  final Map<String, List<ArtworkPageImage>> pages;
  final Map<String, List<ArtworkTag>> tags;
  final List<_DemoInfo> infos;

  @override
  void setSessionId(String? sessionId) {}

  @override
  void setProxy(String? proxyUrl) {}

  @override
  Future<ArtworkFeed> fetchRanking({
    required RankingMode mode,
    required int page,
  }) async => ArtworkFeed(items: artworks, total: null, hasMore: false);

  @override
  Future<ArtworkFeed> fetchRecommended() async => ArtworkFeed(
    items: artworks.take(8).toList(),
    total: null,
    hasMore: false,
  );

  @override
  Future<ArtworkFeed> search(SearchQuery query) async => ArtworkFeed(
    items: artworks.take(8).toList(),
    total: 8,
    hasMore: false,
    relatedTags: const [
      '星空',
      '風景',
      'ファンタジー',
      '透明感',
      '夕暮れ',
      '光と影',
      '少女',
      '初音ミク',
    ],
  );

  @override
  Future<ArtworkFeed> fetchFollowing({
    required int page,
    bool includeR18 = false,
  }) async => ArtworkFeed(
    items: artworks.take(8).toList(),
    total: null,
    hasMore: false,
  );

  final Set<String> _followedAuthors = {'8001'};

  @override
  Future<UserProfile> fetchUserProfile(String userId) async {
    final artist = artworks.firstWhere(
      (item) => item.authorId == userId,
      orElse: () => artworks.first,
    );
    return UserProfile(
      id: userId,
      name: artist.authorName,
      avatarUrl: '',
      backgroundUrl: '',
      pixivId: null,
      comment: '静かな夜と、光の在りかを描いています。\n作品の無断転載はお控えください。',
      webpage: null,
      twitterUrl: null,
      isFollowed: _followedAuthors.contains(userId),
      isBlocking: false,
      isMypixiv: false,
      premium: false,
      followingCount: 328,
      mypixivCount: 12,
    );
  }

  @override
  Future<UserWorksPage> fetchUserWorks(
    String userId, {
    required int offset,
    int limit = 24,
  }) async {
    final slice = artworks.skip(offset).take(limit).toList();
    final next = offset + slice.length;
    return UserWorksPage(
      items: slice,
      total: artworks.length,
      nextOffset: next < artworks.length ? next : null,
    );
  }

  @override
  Future<void> followUser(String userId) async {
    _followedAuthors.add(userId);
  }

  @override
  Future<void> unfollowUser(String userId) async {
    _followedAuthors.remove(userId);
  }

  @override
  Future<void> setArtworkBookmark(
    String artworkId, {
    required bool bookmarked,
    String? bookmarkId,
  }) async {}

  @override
  Future<void> setArtworkLike(String artworkId, {required bool liked}) async {}

  @override
  Future<List<TagSuggestion>> autocomplete(String word) async =>
      word.trim() == '星'
      ? const [
          TagSuggestion(tag: '星降る夜', translation: '星降之夜'),
          TagSuggestion(tag: '星屑', translation: '星屑'),
          TagSuggestion(tag: '星街すいせい'),
        ]
      : const [];

  @override
  Future<ArtworkDetail> fetchArtwork(String id) async {
    final existing = details[id];
    if (existing != null) return existing;
    final artwork = artworks.firstWhere((item) => item.id == id);
    return ArtworkDetail(
      artwork: artwork,
      tags: tags[id] ?? [for (final tag in artwork.tags) ArtworkTag(name: tag)],
      caption: artwork.description,
      originalUrl: artwork.thumbnailUrl,
      regularUrl: artwork.thumbnailUrl,
    );
  }

  @override
  Future<List<ArtworkPageImage>> fetchPages(String id) async {
    final existing = pages[id];
    if (existing != null) return existing;
    final artwork = artworks.firstWhere((item) => item.id == id);
    return [
      ArtworkPageImage(
        width: artwork.width,
        height: artwork.height,
        urls: {
          'original': artwork.thumbnailUrl,
          'regular': artwork.thumbnailUrl,
        },
      ),
    ];
  }

  @override
  Future<UgoiraMeta> fetchUgoiraMeta(String id) async =>
      throw StateError('The offline screenshot dataset does not load ugoira.');

  @override
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 128 * 1024 * 1024,
    void Function(int received, int? total)? onProgress,
    void Function(Uint8List chunk, int received, int? total)? onChunk,
  }) async => throw StateError('No network in the offline screenshot dataset.');

  @override
  Future<bool> validateSession() async => true;

  @override
  void close() {}
}

/// 截图里的缓存占用演示，不读写磁盘。
class _ShotCache implements PixivCache {
  CacheStats _stats = const CacheStats(
    imageBytes: 34 * 1024 * 1024,
    imageFiles: 148,
    ugoiraBytes: 96 * 1024 * 1024,
    ugoiraFiles: 12,
  );

  @override
  bool get enabled => true;

  @override
  int get imageLimit => PixivCache.defaultImageLimit;

  @override
  int get ugoiraLimit => PixivCache.defaultUgoiraLimit;

  @override
  Directory? get directory =>
      Directory(r'C:\Users\Demo\AppData\Local\Temp\pixiv_cache');

  @override
  void setLimits({required int imageLimit, required int ugoiraLimit}) {}

  @override
  Future<void> useDirectory(Directory directory) async {}

  @override
  Future<CacheMigrationResult> relocate(Directory destination) async =>
      const CacheMigrationResult(files: 0, bytes: 0, changed: false);

  @override
  Future<CacheStats> stats() async => _stats;

  @override
  Future<void> clearImages() async {
    _stats = CacheStats(
      ugoiraBytes: _stats.ugoiraBytes,
      ugoiraFiles: _stats.ugoiraFiles,
    );
  }

  @override
  Future<void> clearUgoira() async {
    _stats = CacheStats(
      imageBytes: _stats.imageBytes,
      imageFiles: _stats.imageFiles,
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
  Future<bool> writeImage(String url, Uint8List bytes) async => false;

  @override
  Future<Uint8List?> readUgoira(String artworkId, UgoiraMeta meta) async =>
      null;

  @override
  Future<bool> writeUgoira(
    String artworkId,
    UgoiraMeta meta,
    Uint8List zipBytes,
  ) async => false;
}
