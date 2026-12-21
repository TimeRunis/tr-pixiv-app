import 'package:flutter_test/flutter_test.dart';
import 'package:tr_pixiv/data/curated_tags.dart';
import 'package:tr_pixiv/data/models.dart';

import 'support/fixtures.dart';

void main() {
  group('画作解析', () {
    test('搜索响应', () {
      final page = ArtworkFeed.fromSearchJson(sampleSearchJson(), page: 1);
      expect(page.items, hasLength(2));
      expect(page.total, 125);
      expect(page.hasMore, isTrue);
      expect(page.relatedTags, ['星空', 'オリジナル', '夜景']);
      final artwork = page.items.first;
      expect(artwork.id, '1001');
      expect(artwork.title, '星海の少女 0');
      expect(artwork.authorName, '灯野');
      expect(artwork.bookmarkCount, 12345);
      expect(artwork.viewCount, 345678);
      expect(artwork.type, ArtworkType.illustration);
      expect(artwork.tags, contains('星空'));
      expect(artwork.createDate, isNotNull);
    });

    test('搜索最后一页没有更多', () {
      final page = ArtworkFeed.fromSearchJson(
        sampleSearchJson(total: 2),
        page: 1,
      );
      expect(page.hasMore, isFalse);
    });

    test('关注新作按 page.ids 排序并识别最后一页', () {
      final page = ArtworkFeed.fromFollowingJson(
        sampleFollowingJson(),
        page: 1,
      );
      expect(page.items.map((item) => item.id), ['502', '501']);
      expect(page.hasMore, isTrue);
      final last = ArtworkFeed.fromFollowingJson(
        sampleFollowingJson(isLastPage: true),
        page: 2,
      );
      expect(last.hasMore, isFalse);
      expect(ArtworkFeed.fromFollowingJson({}, page: 1).items, isEmpty);
    });

    test('排行榜响应兼容下划线与指标字段', () {
      final page = ArtworkFeed.fromRankingJson(sampleRankingJson(), page: 1);
      expect(page.items.single.id, '2001');
      expect(page.items.single.bookmarkCount, 5678);
      expect(page.items.single.viewCount, 42100);
      expect(page.items.single.bookmarkCount, 5678);
      expect(page.items.single.pageCount, 2);
      expect(page.hasMore, isTrue);
    });

    test('详情、标签翻译和页面列表', () {
      final detail = ArtworkDetail.fromJson(sampleDetailJson());
      expect(detail.artwork.id, '1001');
      expect(detail.artwork.thumbnailUrl, contains('_master1200.jpg'));
      expect(detail.tags, hasLength(3));
      expect(detail.tags.first.displayName, 'オリジナル · 原创');
      expect(detail.caption, '静かな夜の少女。');
      expect(detail.originalUrl, contains('img-original'));

      final pages = (samplePagesJson()['body'] as List)
          .map(
            (raw) => ArtworkPageImage.fromJson(
              Map<String, dynamic>.from(raw as Map),
            ),
          )
          .toList();
      expect(pages, hasLength(2));
      expect(pages[1].original, contains('1001_p1.png'));
    });

    test('Ugoira 元数据与帧时长', () {
      final meta = UgoiraMeta.fromJson(sampleUgoiraMetaJson());
      expect(meta.frames, hasLength(2));
      expect(meta.totalDurationMs, 200);
      expect(meta.zipUrl, endsWith('.zip'));
      expect(meta.previewUrl, endsWith('.jpg'));
    });

    test('详情会清理说明字段中的 HTML，并兼容真实排行字段', () {
      final raw = sampleDetailJson();
      final body = raw['body'] as Map<String, dynamic>;
      body['description'] =
          '<a href="/jump.php?url">https://x.com/artist</a><br>新作 &amp; 草稿';
      final detail = ArtworkDetail.fromJson(raw);
      expect(detail.caption, 'https://x.com/artist\n新作 & 草稿');
      expect(detail.caption.contains('<a'), isFalse);

      final page = ArtworkFeed.fromRankingJson({
        'contents': [
          {
            'illust_id': 7,
            'title': 'test',
            'illust_type': '0',
            'illust_page_count': '4',
            'illust_content_type': {'sexual': 1},
            'date': '2026年12月19日 04:00',
            'view_count': 4321,
            'tags': ['tag'],
          },
        ],
        'next': false,
      }, page: 1);
      expect(page.items.single.pageCount, 4);
      expect(page.items.single.xRestrict, 1);
      expect(page.items.single.viewCount, 4321);
      expect(page.items.single.createDate, DateTime(2026, 12, 19, 4));
    });

    test('历史记录往返 JSON', () {
      final artwork = Artwork.fromJson(sampleArtworkJson(illustType: 2));
      final restored = Artwork.fromJson(artwork.toJson());
      expect(restored.id, artwork.id);
      expect(restored.title, artwork.title);
      expect(restored.isUgoira, isTrue);
      expect(restored.bookmarkCount, artwork.bookmarkCount);
      expect(restored.tags, artwork.tags);
    });
  });

  group('标签补全解析', () {
    test('解析 Pixiv 两种候选结构', () {
      expect(
        parseTagSuggestions({
          'error': false,
          'body': {
            'candidates': [
              {'tag': '星空', 'translation': '星空', 'romaji': 'hoshizora'},
              {'word': '夜空', 'translated_name': '夜空'},
              {'tag': '星空'},
              '花火',
            ],
          },
        }).map((item) => item.tag),
        ['星空', '夜空', '花火'],
      );
      expect(
        parseTagSuggestions({
          'candidates': [
            {'tag_name': '天使', 'tag_translation': '天使'},
            {'tag': '星', 'type': 'prefix'},
          ],
        }).first.displayName,
        '天使',
      );
      expect(parseTagSuggestions({'foo': 'bar'}), isEmpty);
    });

    test('本地候选前缀优先并去重', () {
      final suggestions = localTagSuggestions('星');
      expect(suggestions.first.tag, '星空');
      expect(suggestions.any((item) => item.tag == '星空'), isTrue);
      expect(suggestions.where((item) => item.tag == '星空'), hasLength(1));
      // 只匹配标签本体，避免因为中文标题里偶然含有“星”而干扰补全。
      expect(suggestions.any((item) => item.tag == '崩壊：スターレイル'), isFalse);
    });

    test('多标签输入只补全最后一个片段', () {
      expect(activeTagToken('女の子 星'), '星');
      expect(applyTagSuggestion('女の子 星', '星空'), '女の子 星空');
      expect(applyTagSuggestion('星', '星空'), '星空');
    });

    test('合并时优先保留内置标签说明与远程补充', () {
      const local = TagSuggestion(
        tag: '光と影',
        label: '光影',
        note: '内置说明',
        curated: true,
      );
      const remote = TagSuggestion(
        tag: '光と影',
        translation: '光与影',
        romaji: 'hikari to kage',
      );
      final merged = mergeTagSuggestions([local], [remote]);
      expect(merged, hasLength(1));
      expect(merged.single.displayName, '光影');
      expect(merged.single.romaji, 'hikari to kage');
      expect(merged.single.curated, isTrue);
    });

    test('精选标签数据完整且覆盖五类', () {
      expect(curatedTags.length, greaterThanOrEqualTo(50));
      expect(curatedCategories.map((item) => item.id).toSet(), {
        'quality',
        'style',
        'light',
        'theme',
        'ip',
      });
      for (final category in curatedCategories) {
        expect(tagsInCategory(category.id), isNotEmpty);
      }
      expect(
        curatedTags.map((item) => item.tag).toSet().length,
        curatedTags.length,
      );
      expect(curatedTags.first.tag, '1000users入り');
    });
  });

  group('画师资料', () {
    test('解析 UserProfile 并保留关注状态与简介', () {
      final profile = UserProfile.fromJson(
        sampleUserProfileJson(isFollowed: true),
      );
      expect(profile.id, '9001');
      expect(profile.displayName, '灯野');
      expect(profile.pixivId, 'hidano');
      expect(profile.avatarUrl, startsWith('https://i.pximg.net/'));
      expect(profile.comment, '星と夜の風景を描いています。');
      expect(profile.isFollowed, isTrue);
      expect(profile.followingCount, 50);
      expect(profile.copyWith(isFollowed: false).isFollowed, isFalse);
      expect(profile.copyWith(isFollowed: false).name, '灯野');
    });
  });
}
