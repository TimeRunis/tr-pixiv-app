import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tr_pixiv/data/models.dart';
import 'package:tr_pixiv/data/pixiv_client.dart';

import 'support/fixtures.dart';

http.Response jsonResponse(Object body, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  test('排行榜请求参数与响应解析', () async {
    late http.Request captured;
    final client = PixivClient(
      httpClient: MockClient((request) async {
        captured = request;
        return jsonResponse(sampleRankingJson());
      }),
    );
    final page = await client.fetchRanking(mode: RankingMode.weekly, page: 2);
    expect(captured.url.host, 'www.pixiv.net');
    expect(captured.url.path, '/ranking.php');
    expect(captured.url.queryParameters['format'], 'json');
    expect(captured.url.queryParameters['mode'], 'weekly');
    expect(captured.url.queryParameters['content'], 'illust');
    expect(captured.url.queryParameters['p'], '2');
    expect(captured.headers['Referer'], 'https://www.pixiv.net/');
    expect(captured.headers.containsKey('Cookie'), isFalse);
    expect(page.items.single.id, '2001');
  });

  test('搜索请求包含完整筛选条件与会话 Cookie', () async {
    late http.Request captured;
    final client = PixivClient(
      httpClient: MockClient((request) async {
        captured = request;
        return jsonResponse(sampleSearchJson());
      }),
    )..setSessionId('12345678_abcdef123456');
    final page = await client.search(
      const SearchQuery(
        keyword: '星海 少女',
        page: 3,
        order: SearchOrder.popular,
        match: SearchMatch.title,
        type: SearchType.ugoira,
        rating: ContentRating.safe,
      ),
    );
    expect(captured.url.pathSegments, [
      'ajax',
      'search',
      'illustrations',
      '星海 少女',
    ]);
    expect(captured.url.queryParameters, containsPair('word', '星海 少女'));
    expect(captured.url.queryParameters, containsPair('order', 'popular_d'));
    expect(captured.url.queryParameters, containsPair('s_mode', 's_tc'));
    expect(captured.url.queryParameters, containsPair('type', 'ugoira'));
    expect(captured.url.queryParameters, containsPair('mode', 'safe'));
    expect(captured.url.queryParameters, containsPair('p', '3'));
    expect(captured.headers['Cookie'], 'PHPSESSID=12345678_abcdef123456');
    expect(page.items, hasLength(2));
  });

  test('空关键词在发起请求前被拒绝', () async {
    var called = false;
    final client = PixivClient(
      httpClient: MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      }),
    );
    await expectLater(
      client.search(const SearchQuery(keyword: '  ', page: 1)),
      throwsA(isA<PixivException>()),
    );
    expect(called, isFalse);
  });

  test('关注新作请求携带会话并解析 page.ids / thumbnails.illust', () async {
    late http.Request captured;
    final client = PixivClient(
      httpClient: MockClient((request) async {
        captured = request;
        return jsonResponse(sampleFollowingJson());
      }),
    )..setSessionId('12345678_abcdef123456');
    final page = await client.fetchFollowing(page: 2, includeR18: true);
    expect(captured.url.path, '/ajax/follow_latest/illust');
    expect(captured.url.queryParameters['mode'], 'all');
    expect(captured.url.queryParameters['p'], '2');
    expect(captured.url.queryParameters['lang'], 'zh');
    expect(captured.headers['Cookie'], 'PHPSESSID=12345678_abcdef123456');
    expect(page.items.map((item) => item.id), ['502', '501']);
    expect(page.hasMore, isTrue);

    final safePage = await client.fetchFollowing(page: 1);
    expect(safePage.items, hasLength(2));
  });

  test('关注新作关闭 R-18 时仍请求 mode=all，并在客户端过滤 R-18', () async {
    final payload = sampleFollowingJson();
    final illusts =
        ((payload['body'] as Map)['thumbnails'] as Map)['illust'] as List;
    for (final raw in illusts) {
      if ((raw as Map)['id'] == '501') raw['xRestrict'] = 1;
    }
    final modes = <String?>[];
    final client = PixivClient(
      httpClient: MockClient((request) async {
        modes.add(request.url.queryParameters['mode']);
        return jsonResponse(payload);
      }),
    )..setSessionId('12345678_abcdef123456');

    final safe = await client.fetchFollowing(page: 1);
    expect(modes, ['all']);
    expect(safe.items.map((item) => item.id), ['502']);
    expect(safe.hasMore, isTrue);

    final all = await client.fetchFollowing(page: 1, includeR18: true);
    expect(modes, ['all', 'all']);
    expect(all.items.map((item) => item.id), ['502', '501']);
  });

  test('作品详情、页面、Ugoira 元数据', () async {
    final client = PixivClient(
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (path == '/ajax/illust/1001') {
          return jsonResponse(sampleDetailJson(illustType: 2));
        }
        if (path == '/ajax/illust/1001/pages') {
          return jsonResponse(samplePagesJson());
        }
        if (path == '/ajax/illust/1001/ugoira_meta') {
          return jsonResponse(sampleUgoiraMetaJson());
        }
        return http.Response('{}', 404);
      }),
    );
    final detail = await client.fetchArtwork('1001');
    expect(detail.artwork.isUgoira, isTrue);
    expect(detail.tags.first.translation, '原创');
    expect(await client.fetchPages('1001'), hasLength(2));
    final meta = await client.fetchUgoiraMeta('1001');
    expect(meta.frames, hasLength(2));
  });

  test('在线标签补全使用 rpc 接口，失败时回退到 suggest_by_word', () async {
    final paths = <String>[];
    final client = PixivClient(
      httpClient: MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/rpc/cps.php') {
          return jsonResponse({'error': true, 'message': 'changed'});
        }
        return jsonResponse({
          'body': {
            'candidates': [
              {'tag_name': '星空', 'tag_translation': '星空'},
              {'tag': '夜空'},
            ],
          },
        });
      }),
    );
    final suggestions = await client.autocomplete('星');
    expect(paths, ['/rpc/cps.php', '/ajax/tags/suggest_by_word']);
    expect(suggestions.map((item) => item.tag), ['星空', '夜空']);
  });

  test('在线标签补全解析真实 rpc 候选结构', () async {
    late Uri uri;
    final client = PixivClient(
      httpClient: MockClient((request) async {
        uri = request.url;
        return jsonResponse({
          'candidates': [
            {
              'tag_name': '星街すいせい',
              'access_count': '667831509',
              'type': 'prefix',
            },
            {
              'tag_name': '星(スターレイル)',
              'tag_translation': '星(星穹铁道)',
              'type': 'tag_translation',
            },
          ],
        });
      }),
    );
    final suggestions = await client.autocomplete('星');
    expect(uri.path, '/rpc/cps.php');
    expect(uri.queryParameters['keyword'], '星');
    expect(suggestions.first.tag, '星街すいせい');
    expect(suggestions.last.displayName, '星(星穹铁道)');
  });

  test('服务端错误会转换成可操作的提示', () async {
    final client = PixivClient(
      httpClient: MockClient((_) async {
        return jsonResponse({'error': true, 'message': 'ログインが必要です'});
      }),
    );
    await expectLater(
      client.fetchRanking(mode: RankingMode.daily, page: 1),
      throwsA(
        isA<PixivException>()
            .having((error) => error.needsLogin, 'needsLogin', isTrue)
            .having((error) => error.message, 'message', contains('登录')),
      ),
    );

    final notFound = PixivClient(
      httpClient: MockClient((_) async {
        return http.Response('<html>not found</html>', 404);
      }),
    );
    await expectLater(
      notFound.fetchArtwork('missing'),
      throwsA(
        isA<PixivException>()
            .having((error) => error.statusCode, 'statusCode', 404)
            .having((error) => error.message, 'message', contains('没有找到')),
      ),
    );
  });

  test('下载 Ugoira 时校验域名、大小并报告进度', () async {
    final bytes = List<int>.generate(4096, (index) => index % 251);
    late http.Request captured;
    final client = PixivClient(
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response.bytes(
          bytes,
          200,
          headers: {'content-length': '${bytes.length}'},
        );
      }),
    );
    final progress = <int>[];
    final result = await client.downloadBytes(
      'https://i.pximg.net/img-zip-ugoira/img/2026/01/02/1001_ugoira1920x1080.zip',
      maxBytes: 5000,
      onProgress: (received, total) => progress.add(received),
    );
    expect(result, bytes);
    expect(progress, isNotEmpty);
    expect(progress.last, bytes.length);
    expect(captured.headers['Referer'], 'https://www.pixiv.net/');

    await expectLater(
      client.downloadBytes('https://example.com/file.zip'),
      throwsA(isA<PixivException>()),
    );
    await expectLater(
      client.downloadBytes('https://i.pximg.net/too-big.zip', maxBytes: 100),
      throwsA(isA<PixivException>()),
    );
  });

  test('网络异常给出中文提示', () async {
    final client = PixivClient(
      httpClient: MockClient(
        (_) async => throw http.ClientException('offline'),
      ),
    );
    await expectLater(
      client.fetchRanking(mode: RankingMode.daily, page: 1),
      throwsA(
        isA<PixivException>().having(
          (error) => error.message,
          'message',
          contains('网络'),
        ),
      ),
    );
  });

  test('画师资料通过 profile/all + profile/illusts 分页加载作品', () async {
    late Uri worksUri;
    final client = PixivClient(
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (path == '/ajax/user/9001') {
          expect(request.url.queryParameters['full'], '1');
          return jsonResponse(sampleUserProfileJson(isFollowed: true));
        }
        if (path == '/ajax/user/9001/profile/all') {
          return jsonResponse(sampleProfileAllJson());
        }
        if (path == '/ajax/user/9001/profile/illusts') {
          worksUri = request.url;
          final ids =
              request.url.queryParametersAll['ids[]'] ?? const <String>[];
          return jsonResponse(sampleUserWorksJson(ids));
        }
        return http.Response('{}', 404);
      }),
    );

    final profile = await client.fetchUserProfile('9001');
    expect(profile.displayName, '灯野');
    expect(profile.isFollowed, isTrue);
    expect(profile.followingCount, 50);

    final first = await client.fetchUserWorks('9001', offset: 0, limit: 2);
    expect(worksUri.queryParametersAll['ids[]'], ['7003', '7002']);
    expect(worksUri.queryParameters['work_category'], 'illustManga');
    expect(worksUri.queryParameters['is_first_page'], '1');
    expect(first.total, 3);
    expect(first.nextOffset, 2);
    expect(first.hasMore, isTrue);
    expect(first.items.map((item) => item.id), ['7003', '7002']);
    expect(first.items.first.authorId, '9001');

    final second = await client.fetchUserWorks('9001', offset: 2, limit: 2);
    expect(worksUri.queryParametersAll['ids[]'], ['7001']);
    expect(worksUri.queryParameters['is_first_page'], '0');
    expect(second.items.single.id, '7001');
    expect(second.nextOffset, isNull);
    expect(second.hasMore, isFalse);

    final beyond = await client.fetchUserWorks('9001', offset: 99, limit: 2);
    expect(beyond.items, isEmpty);
    expect(beyond.total, 3);
  });

  test('关注与取关使用 CSRF、会话 Cookie 和对应的表单端点', () async {
    final requests = <http.Request>[];
    const html =
        r'''<script id="__NEXT_DATA__">{"props":{"pageProps":{"serverSerializedPreloadedState":"{\"api\":{\"token\":\"csrf123\"}}"}}}</script>''';
    final client = PixivClient(
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET' && request.url.path == '/') {
          return http.Response(html, 200);
        }
        if (request.url.path == '/bookmark_add.php') {
          return http.Response(
            '[]',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/rpc_group_setting.php') {
          return jsonResponse({'error': false, 'message': ''});
        }
        return http.Response('{}', 404);
      }),
    )..setSessionId('12345678_abcdef123456');

    await client.followUser('9001');
    await client.unfollowUser('9001');
    expect(requests.map((request) => '${request.method} ${request.url.path}'), [
      'GET /',
      'POST /bookmark_add.php',
      'POST /rpc_group_setting.php',
    ]);
    expect(requests[0].headers['Cookie'], 'PHPSESSID=12345678_abcdef123456');
    final add = requests[1];
    expect(add.headers['x-csrf-token'], 'csrf123');
    expect(add.headers['Cookie'], 'PHPSESSID=12345678_abcdef123456');
    expect(
      add.headers['content-type'],
      contains('application/x-www-form-urlencoded'),
    );
    expect(Uri.splitQueryString(add.body), {
      'mode': 'add',
      'type': 'user',
      'user_id': '9001',
      'tag': '',
      'restrict': '0',
      'format': 'json',
    });
    final remove = requests[2];
    expect(remove.headers['x-csrf-token'], 'csrf123');
    expect(Uri.splitQueryString(remove.body), {
      'mode': 'del',
      'type': 'bookuser',
      'id': '9001',
    });
  });

  test('关注前要求登录，CSRF 失效时刷新一次 token 再重试', () async {
    var called = false;
    final anonymous = PixivClient(
      httpClient: MockClient((_) async {
        called = true;
        return http.Response('[]', 200);
      }),
    );
    await expectLater(
      anonymous.followUser('9001'),
      throwsA(
        isA<PixivException>().having(
          (error) => error.needsLogin,
          'needsLogin',
          isTrue,
        ),
      ),
    );
    expect(called, isFalse);

    var homeCalls = 0;
    var postCalls = 0;
    final client = PixivClient(
      httpClient: MockClient((request) async {
        if (request.method == 'GET') {
          homeCalls++;
          return http.Response(
            '<script>{"api":{"token":"${homeCalls == 1 ? 'old' : 'new'}"}}</script>',
            200,
          );
        }
        postCalls++;
        if (postCalls == 1) {
          return jsonResponse({
            'error': true,
            'message': 'invalid csrf token',
          }, status: 403);
        }
        expect(request.headers['x-csrf-token'], 'new');
        return http.Response('[]', 200);
      }),
    )..setSessionId('12345678_abcdef123456');
    await client.followUser('9001');
    expect(homeCalls, 2);
    expect(postCalls, 2);
  });

  test('CSRF token 解析兼容预加载转义 JSON 与旧版赋值格式', () {
    expect(
      extractPixivCsrfToken(
        r'{"serverSerializedPreloadedState":"{\"api\":{\"token\":\"abc123\"}}"}',
      ),
      'abc123',
    );
    expect(
      extractPixivCsrfToken(
        '<script>pixiv.context.token = "legacy456";</script>',
      ),
      'legacy456',
    );
    expect(extractPixivCsrfToken('<html>no token</html>'), isNull);
  });
}
