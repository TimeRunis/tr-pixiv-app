import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/services/network_proxy.dart';
import 'models.dart';

const pixivUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
const pixivImageHeaders = <String, String>{
  'User-Agent': pixivUserAgent,
  'Referer': 'https://www.pixiv.net/',
};

class PixivException implements Exception {
  const PixivException(
    this.message, {
    this.needsLogin = false,
    this.premiumRequired = false,
    this.statusCode,
  });

  final String message;
  final bool needsLogin;
  final bool premiumRequired;
  final int? statusCode;

  @override
  String toString() => message;
}

String errorMessage(Object error) {
  if (error is PixivException) return error.message;
  return '操作没有完成，请稍后重试。';
}

abstract class PixivApi {
  void setSessionId(String? sessionId);

  void setProxy(String? proxyUrl);

  Future<ArtworkFeed> fetchRanking({
    required RankingMode mode,
    required int page,
  });

  Future<ArtworkFeed> fetchRecommended();

  Future<ArtworkFeed> search(SearchQuery query);

  Future<ArtworkFeed> fetchFollowing({
    required int page,
    bool includeR18 = false,
  });

  Future<UserProfile> fetchUserProfile(String userId);

  Future<UserWorksPage> fetchUserWorks(
    String userId, {
    required int offset,
    int limit = 24,
  });

  Future<void> followUser(String userId);

  Future<void> unfollowUser(String userId);

  Future<void> setArtworkBookmark(
    String artworkId, {
    required bool bookmarked,
    String? bookmarkId,
  });

  Future<void> setArtworkLike(String artworkId, {required bool liked});

  Future<List<TagSuggestion>> autocomplete(String word);

  Future<ArtworkDetail> fetchArtwork(String id);

  Future<List<ArtworkPageImage>> fetchPages(String id);

  Future<UgoiraMeta> fetchUgoiraMeta(String id);

  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 128 * 1024 * 1024,
    void Function(int received, int? total)? onProgress,
    void Function(Uint8List chunk, int received, int? total)? onChunk,
  });

  Future<bool> validateSession();

  void close();
}

/// 基于 pixiv 网页端公开接口的客户端。
///
/// 这是非官方接口，应用不内置任何账号或密钥。登录后只保存用户自己的
/// `PHPSESSID`，并以普通 HTTPS 请求访问 pixiv.net。
class PixivClient implements PixivApi {
  PixivClient({
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 20),
  }) : _injectedHttpClient = httpClient,
       _http = httpClient ?? createProxiedHttpClient();

  http.Client _http;
  final http.Client? _injectedHttpClient;
  String? _proxyUrl;
  final Duration timeout;
  String? _sessionId;
  String? _csrfToken;

  @override
  void setSessionId(String? sessionId) {
    final normalized = (sessionId == null || sessionId.trim().isEmpty)
        ? null
        : sessionId.trim();
    if (normalized != _sessionId) _csrfToken = null;
    _sessionId = normalized;
  }

  @override
  void setProxy(String? proxyUrl) {
    if (_injectedHttpClient != null) return;
    final normalized = (proxyUrl == null || proxyUrl.trim().isEmpty)
        ? null
        : proxyUrl.trim();
    if (normalized == _proxyUrl) return;
    _proxyUrl = normalized;
    _csrfToken = null;
    _http.close();
    _http = createProxiedHttpClient(proxyUrl: normalized);
  }

  Map<String, String> get _headers => {
    'User-Agent': pixivUserAgent,
    'Accept': 'application/json, text/plain, */*',
    'Accept-Language': 'zh-CN,zh;q=0.9,ja;q=0.8,en;q=0.6',
    'Referer': 'https://www.pixiv.net/',
    if (_sessionId != null) 'Cookie': 'PHPSESSID=$_sessionId',
  };

  @override
  Future<ArtworkFeed> fetchRanking({
    required RankingMode mode,
    required int page,
  }) async {
    if (page < 1) throw ArgumentError.value(page, 'page', '页码从 1 开始');
    final uri = Uri.https('www.pixiv.net', '/ranking.php', {
      'format': 'json',
      'mode': mode.apiValue,
      'content': 'illust',
      'p': '$page',
      'lang': 'zh',
    });
    final json = await _getJson(uri);
    return ArtworkFeed.fromRankingJson(json, page: page);
  }

  @override
  Future<ArtworkFeed> fetchRecommended() async {
    final uri = Uri.https('www.pixiv.net', '/ajax/discovery/artworks', {
      'mode': 'all',
      'limit': '48',
    });
    return ArtworkFeed.fromRecommendedJson(await _getJson(uri));
  }

  @override
  Future<ArtworkFeed> search(SearchQuery query) async {
    final keyword = query.keyword.trim();
    if (keyword.isEmpty) {
      throw const PixivException('请输入要搜索的标签、作品名或画师名。');
    }
    if (query.page < 1) {
      throw ArgumentError.value(query.page, 'page', '页码从 1 开始');
    }
    final uri = Uri(
      scheme: 'https',
      host: 'www.pixiv.net',
      pathSegments: ['ajax', 'search', query.type.endpoint, keyword],
      queryParameters: {
        'word': keyword,
        'order': query.order.apiValue,
        'mode': query.rating.apiValue,
        's_mode': query.match.apiValue,
        'type': query.type.apiValue,
        'p': '${query.page}',
        'lang': 'zh',
      },
    );
    final json = await _getJson(uri);
    return ArtworkFeed.fromSearchJson(json, page: query.page);
  }

  @override
  Future<ArtworkFeed> fetchFollowing({
    required int page,
    bool includeR18 = false,
  }) async {
    if (page < 1) throw ArgumentError.value(page, 'page', '页码从 1 开始');
    // pixiv 的关注新作接口实际只接受 mode=all / mode=r18；传 safe 会被拒绝。
    // mode=all 同时包含全年龄与 R-18 作品，关闭 R-18 时在本地按 xRestrict 过滤。
    final uri = Uri.https('www.pixiv.net', '/ajax/follow_latest/illust', {
      'mode': 'all',
      'p': '$page',
      'lang': 'zh',
    });
    final json = await _getJson(uri);
    final feed = ArtworkFeed.fromFollowingJson(json, page: page);
    if (includeR18) return feed;
    return ArtworkFeed(
      items: List.unmodifiable(
        feed.items.where((artwork) => artwork.xRestrict <= 0),
      ),
      total: feed.total,
      hasMore: feed.hasMore,
      relatedTags: feed.relatedTags,
    );
  }

  @override
  Future<UserProfile> fetchUserProfile(String userId) async {
    final id = userId.trim();
    if (id.isEmpty) throw ArgumentError.value(userId, 'userId', '画师 ID 不能为空');
    final uri = Uri.https('www.pixiv.net', '/ajax/user/$id', {
      'full': '1',
      'lang': 'zh',
    });
    final profile = UserProfile.fromJson(await _getJson(uri));
    if (profile.id.isEmpty) {
      throw const PixivException('没有读取到这个画师的主页，账号可能已失效或不可见。');
    }
    return profile;
  }

  @override
  Future<UserWorksPage> fetchUserWorks(
    String userId, {
    required int offset,
    int limit = 24,
  }) async {
    final id = userId.trim();
    if (id.isEmpty) throw ArgumentError.value(userId, 'userId', '画师 ID 不能为空');
    if (offset < 0) throw ArgumentError.value(offset, 'offset', '偏移量不能为负');
    if (limit < 1 || limit > 50) {
      throw ArgumentError.value(limit, 'limit', '每页应为 1 到 50 件作品');
    }
    final allJson = await _getJson(
      Uri.https('www.pixiv.net', '/ajax/user/$id/profile/all', {'lang': 'zh'}),
    );
    final ids = _userWorkIds(allJson);
    if (offset >= ids.length) {
      return UserWorksPage(
        items: const [],
        total: ids.length,
        nextOffset: null,
      );
    }
    final slice = ids.skip(offset).take(limit).toList(growable: false);
    final worksJson = await _getJson(
      Uri.https('www.pixiv.net', '/ajax/user/$id/profile/illusts', {
        'ids[]': slice,
        'work_category': 'illustManga',
        'is_first_page': offset == 0 ? '1' : '0',
        'lang': 'zh',
      }),
    );
    final body = worksJson['body'];
    final rawWorks = body is Map ? body['works'] : null;
    final worksById = <String, Artwork>{};
    if (rawWorks is Map) {
      for (final entry in rawWorks.entries) {
        if (entry.value is! Map) continue;
        final artwork = Artwork.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
        if (artwork.id.isNotEmpty) worksById[artwork.id] = artwork;
      }
    } else if (rawWorks is List) {
      for (final raw in rawWorks) {
        if (raw is! Map) continue;
        final artwork = Artwork.fromJson(Map<String, dynamic>.from(raw));
        if (artwork.id.isNotEmpty) worksById[artwork.id] = artwork;
      }
    }
    final items = <Artwork>[
      for (final workId in slice)
        if (worksById[workId] != null) worksById[workId]!,
    ];
    final next = offset + slice.length;
    return UserWorksPage(
      items: List.unmodifiable(items),
      total: ids.length,
      nextOffset: next < ids.length ? next : null,
    );
  }

  @override
  Future<void> followUser(String userId) => _changeFollow(userId, follow: true);

  @override
  Future<void> unfollowUser(String userId) =>
      _changeFollow(userId, follow: false);

  Future<void> _changeFollow(String userId, {required bool follow}) async {
    final id = userId.trim();
    if (id.isEmpty) throw ArgumentError.value(userId, 'userId', '画师 ID 不能为空');
    if (_sessionId == null) {
      throw const PixivException('登录 pixiv 后才能关注或取消关注画师。', needsLogin: true);
    }
    if (follow) {
      await _postForm(Uri.https('www.pixiv.net', '/bookmark_add.php'), {
        'mode': 'add',
        'type': 'user',
        'user_id': id,
        'tag': '',
        'restrict': '0',
        'format': 'json',
      });
    } else {
      await _postForm(Uri.https('www.pixiv.net', '/rpc_group_setting.php'), {
        'mode': 'del',
        'type': 'bookuser',
        'id': id,
      });
    }
  }

  @override
  Future<void> setArtworkBookmark(
    String artworkId, {
    required bool bookmarked,
    String? bookmarkId,
  }) async {
    final id = artworkId.trim();
    if (id.isEmpty) throw ArgumentError.value(artworkId, 'artworkId');
    if (_sessionId == null) {
      throw const PixivException('登录 pixiv 后才能收藏作品。', needsLogin: true);
    }
    if (bookmarked) {
      await _postArtworkAction(
        Uri.https('www.pixiv.net', '/ajax/illusts/bookmarks/add'),
        {'illust_id': id, 'restrict': 0, 'comment': '', 'tags': <String>[]},
      );
      return;
    }
    final normalizedBookmarkId = bookmarkId?.trim() ?? '';
    final fields = <String, dynamic>{
      if (normalizedBookmarkId.isNotEmpty) 'bookmark_id': normalizedBookmarkId,
      if (normalizedBookmarkId.isEmpty) 'illust_id': id,
    };
    final deleteUri = Uri.https(
      'www.pixiv.net',
      '/ajax/illusts/bookmarks/delete',
    );
    try {
      await _postArtworkAction(deleteUri, fields);
    } on PixivException catch (error) {
      if (error.needsLogin || normalizedBookmarkId.isEmpty) rethrow;
      await _postArtworkAction(deleteUri, {'bookmarkId': normalizedBookmarkId});
    }
  }

  @override
  Future<void> setArtworkLike(String artworkId, {required bool liked}) async {
    final id = artworkId.trim();
    if (id.isEmpty) throw ArgumentError.value(artworkId, 'artworkId');
    if (_sessionId == null) {
      throw const PixivException('登录 pixiv 后才能给作品点赞。', needsLogin: true);
    }
    final likeUri = Uri.https(
      'www.pixiv.net',
      liked ? '/ajax/illusts/like' : '/ajax/illusts/unlike',
    );
    try {
      await _postArtworkAction(likeUri, {'illust_id': id});
    } on PixivException catch (error) {
      if (error.needsLogin) rethrow;
      await _postArtworkAction(likeUri, {'illustId': id});
    }
  }

  @override
  Future<List<TagSuggestion>> autocomplete(String word) async {
    final keyword = word.trim();
    if (keyword.isEmpty) return const [];
    // 网页端搜索框实时使用的是 rpc/cps.php；按访问热度返回候选标签。
    final rpcUri = Uri.https('www.pixiv.net', '/rpc/cps.php', {
      'keyword': keyword,
      'lang': 'zh',
    });
    try {
      final json = await _getJson(rpcUri);
      return parseTagSuggestions(json);
    } on PixivException catch (error) {
      if (error.needsLogin) rethrow;
      // 保留另一个网页接口作为兼容回退；它可能随网页端改版调整。
      final suggestUri = Uri.https(
        'www.pixiv.net',
        '/ajax/tags/suggest_by_word',
        {'word': keyword, 'content_types_to_count[]': 'illust', 'lang': 'zh'},
      );
      final json = await _getJson(suggestUri);
      return parseTagSuggestions(json);
    }
  }

  @override
  Future<ArtworkDetail> fetchArtwork(String id) async {
    final uri = Uri.https('www.pixiv.net', '/ajax/illust/$id', {'lang': 'zh'});
    final json = await _getJson(uri);
    final detail = ArtworkDetail.fromJson(json);
    if (detail.artwork.id.isEmpty) {
      throw const PixivException('没有读取到作品信息，可能已被删除或设为私密。');
    }
    return detail;
  }

  @override
  Future<List<ArtworkPageImage>> fetchPages(String id) async {
    final uri = Uri.https('www.pixiv.net', '/ajax/illust/$id/pages', {
      'lang': 'zh',
    });
    final json = await _getJson(uri);
    final body = json['body'];
    if (body is! List) {
      throw const PixivException('画作页面数据格式异常，请稍后重试。');
    }
    final pages = <ArtworkPageImage>[];
    for (final raw in body) {
      if (raw is! Map) continue;
      final page = ArtworkPageImage.fromJson(Map<String, dynamic>.from(raw));
      if (page.original.isNotEmpty) pages.add(page);
    }
    if (pages.isEmpty) {
      throw const PixivException('这个作品没有可显示的页面。');
    }
    return pages;
  }

  @override
  Future<UgoiraMeta> fetchUgoiraMeta(String id) async {
    final uri = Uri.https('www.pixiv.net', '/ajax/illust/$id/ugoira_meta', {
      'lang': 'zh',
    });
    final json = await _getJson(uri);
    final meta = UgoiraMeta.fromJson(json);
    if (meta.frames.isEmpty || meta.zipUrl.isEmpty) {
      throw const PixivException('没有读取到动图帧信息，请稍后重试。');
    }
    return meta;
  }

  @override
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 128 * 1024 * 1024,
    void Function(int received, int? total)? onProgress,
    void Function(Uint8List chunk, int received, int? total)? onChunk,
  }) async {
    final uri = Uri.tryParse(url);
    final host = uri?.host.toLowerCase() ?? '';
    if (uri == null ||
        uri.scheme != 'https' ||
        !(host == 'pixiv.net' ||
            host.endsWith('.pixiv.net') ||
            host == 'pximg.net' ||
            host.endsWith('.pximg.net'))) {
      throw const PixivException('动图下载地址不是受信任的 pixiv 地址。');
    }
    try {
      final request = http.Request('GET', uri)
        ..headers.addAll({...pixivImageHeaders, 'Accept': '*/*'});
      // 动图压缩包通常比 API 响应大得多，允许更长的首包与分块间隔。
      final downloadTimeout = timeout < const Duration(seconds: 60)
          ? const Duration(seconds: 60)
          : timeout;
      final response = await _http.send(request).timeout(downloadTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        // 丢弃错误响应流，避免底层连接悬挂。
        await response.stream.drain<void>();
        throw _errorFor(
          '',
          statusCode: response.statusCode,
          contextMessage: '动图下载失败',
        );
      }
      final total = response.contentLength;
      if (total != null && total > maxBytes) {
        throw PixivException(
          '动图文件超过 ${maxBytes ~/ (1024 * 1024)} MB 的安全上限，已停止下载。',
        );
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(downloadTimeout)) {
        if (builder.length + chunk.length > maxBytes) {
          throw PixivException(
            '动图文件超过 ${maxBytes ~/ (1024 * 1024)} MB 的安全上限，已停止下载。',
          );
        }
        builder.add(chunk);
        onChunk?.call(
          chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
          builder.length,
          total,
        );
        onProgress?.call(builder.length, total);
      }
      return builder.takeBytes();
    } on PixivException {
      rethrow;
    } on TimeoutException {
      throw const PixivException('动图下载超时，请检查网络后重试。');
    } on SocketException {
      throw const PixivException('无法连接 pixiv 图片服务器，请检查网络后重试。');
    } on http.ClientException {
      throw const PixivException('动图下载中断，请检查网络后重试。');
    }
  }

  @override
  Future<bool> validateSession() async {
    try {
      await _getJson(
        Uri.https('www.pixiv.net', '/ajax/user/extra', {'lang': 'zh'}),
      );
      return true;
    } on PixivException catch (error) {
      if (error.statusCode != 404) rethrow;
      // 兼容接口变动：这个页面同样只对已登录用户开放。
      await _getJson(
        Uri.https('www.pixiv.net', '/ajax/discovery/artworks', {
          'mode': 'safe',
          'limit': '1',
          'lang': 'zh',
        }),
      );
      return true;
    }
  }

  Future<http.Response> _getResponse(Uri uri) async {
    try {
      return await _http.get(uri, headers: _headers).timeout(timeout);
    } on TimeoutException {
      throw const PixivException('连接 pixiv 超时，请检查网络、代理或稍后重试。');
    } on SocketException {
      throw const PixivException('无法连接 pixiv，请检查网络连接后重试。');
    } on http.ClientException {
      throw const PixivException('网络请求失败，请检查网络后重试。');
    }
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await _getResponse(uri);

    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      decoded = null;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = _extractMessage(decoded);
      throw _errorFor(message, statusCode: response.statusCode);
    }
    if (decoded is! Map) {
      throw PixivException(
        'pixiv 返回了无法识别的内容（HTTP ${response.statusCode}），请稍后重试。',
        statusCode: response.statusCode,
      );
    }
    final map = Map<String, dynamic>.from(decoded);
    if (map['error'] == true) {
      throw _errorFor(_extractMessage(map), statusCode: response.statusCode);
    }
    return map;
  }

  Future<String> _ensureCsrfToken() async {
    final cached = _csrfToken;
    if (cached != null && cached.isNotEmpty) return cached;
    final response = await _getResponse(Uri.https('www.pixiv.net', '/'));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        decoded = null;
      }
      throw _errorFor(
        _extractMessage(decoded),
        statusCode: response.statusCode,
        contextMessage: '无法读取 pixiv 的安全校验信息',
      );
    }
    final html = utf8.decode(response.bodyBytes, allowMalformed: true);
    final token = extractPixivCsrfToken(html);
    if (token == null || token.isEmpty) {
      throw const PixivException('无法读取 pixiv 的安全校验信息，请稍后重试或重新登录。');
    }
    _csrfToken = token;
    return token;
  }

  Future<void> _postForm(Uri uri, Map<String, String> fields) async {
    var retried = false;
    while (true) {
      final token = await _ensureCsrfToken();
      http.Response response;
      try {
        response = await _http
            .post(
              uri,
              headers: {
                ..._headers,
                'Content-Type': 'application/x-www-form-urlencoded',
                'Origin': 'https://www.pixiv.net',
                'x-csrf-token': token,
              },
              body: fields,
            )
            .timeout(timeout);
      } on TimeoutException {
        throw const PixivException('连接 pixiv 超时，请检查网络、代理或稍后重试。');
      } on SocketException {
        throw const PixivException('无法连接 pixiv，请检查网络连接后重试。');
      } on http.ClientException {
        throw const PixivException('网络请求失败，请检查网络后重试。');
      }
      final text = utf8.decode(response.bodyBytes, allowMalformed: true).trim();
      Object? decoded;
      try {
        decoded = text.isEmpty ? null : jsonDecode(text);
      } on FormatException {
        decoded = null;
      }
      final success = response.statusCode >= 200 && response.statusCode < 300;
      if (success && decoded is! Map) {
        if (decoded != null || text.isEmpty) return;
        // 正常情况下返回 JSON 数组/对象；HTML 登录页即使状态码 200 也不能当作成功。
        if (text.toLowerCase().contains('login') || text.contains('ログイン')) {
          throw const PixivException('登录状态已失效，请重新登录 pixiv。', needsLogin: true);
        }
        throw const PixivException('pixiv 返回了无法识别的关注结果，请稍后重试。');
      }
      if (success && decoded is Map && decoded['error'] != true) return;
      if (!retried && response.statusCode == 403) {
        retried = true;
        _csrfToken = null;
        continue;
      }
      final message = decoded is Map
          ? _extractMessage(decoded)
          : decoded is String
          ? _plainText(decoded)
          : '';
      throw _errorFor(
        message,
        statusCode: response.statusCode,
        contextMessage: '关注操作失败',
      );
    }
  }

  Future<void> _postJson(Uri uri, Map<String, dynamic> fields) async {
    var retried = false;
    while (true) {
      final token = await _ensureCsrfToken();
      http.Response response;
      try {
        response = await _http
            .post(
              uri,
              headers: {
                ..._headers,
                'Content-Type': 'application/json; charset=utf-8',
                'Origin': 'https://www.pixiv.net',
                'x-csrf-token': token,
              },
              body: jsonEncode(fields),
            )
            .timeout(timeout);
      } on TimeoutException {
        throw const PixivException('连接 pixiv 超时，请检查网络、代理或稍后重试。');
      } on SocketException {
        throw const PixivException('无法连接 pixiv，请检查网络连接后重试。');
      } on http.ClientException {
        throw const PixivException('网络请求失败，请检查网络后重试。');
      }
      final text = utf8.decode(response.bodyBytes, allowMalformed: true).trim();
      Object? decoded;
      try {
        decoded = text.isEmpty ? null : jsonDecode(text);
      } on FormatException {
        decoded = null;
      }
      final success = response.statusCode >= 200 && response.statusCode < 300;
      if (success && decoded is! Map) {
        if (text.isEmpty) return;
        if (decoded != null) return;
        if (text.toLowerCase().contains('login') || text.contains('ログイン')) {
          throw const PixivException('登录状态已失效，请重新登录 pixiv。', needsLogin: true);
        }
        throw const PixivException('pixiv 返回了无法识别的操作结果，请稍后重试。');
      }
      if (success && decoded is Map && decoded['error'] != true) return;
      if (!retried && response.statusCode == 403) {
        retried = true;
        _csrfToken = null;
        continue;
      }
      final message = decoded is Map
          ? _extractMessage(decoded)
          : decoded is String
          ? _plainText(decoded)
          : '';
      throw _errorFor(
        message,
        statusCode: response.statusCode,
        contextMessage: '作品操作失败',
      );
    }
  }

  Future<void> _postArtworkAction(Uri uri, Map<String, dynamic> fields) async {
    try {
      await _postJson(uri, fields);
    } on PixivException catch (error) {
      if (error.needsLogin ||
          (error.statusCode != null &&
              error.statusCode != 200 &&
              error.statusCode != 400 &&
              error.statusCode != 404 &&
              error.statusCode != 405 &&
              error.statusCode != 415)) {
        rethrow;
      }
      await _postForm(
        uri,
        fields.map((key, value) => MapEntry(key, value.toString())),
      );
    }
  }

  @override
  void close() => _http.close();
}

/// 从 pixiv 首页 HTML（Next.js 的预加载状态）中读取 CSRF token。
///
/// 当前页面把 token 放在 `serverSerializedPreloadedState` 转义后的 JSON 中，
/// 旧版页面则是 `pixiv.context.token`，两种格式都做兼容。
String? extractPixivCsrfToken(String html) {
  final normalized = html.replaceAll(r'\"', '"');
  for (final source in [normalized, html]) {
    final apiToken = RegExp(
      r'"api"\s*:\s*\{\s*"token"\s*:\s*"([A-Za-z0-9_-]+)"',
    ).firstMatch(source);
    if (apiToken != null) return apiToken.group(1);
    final legacy = RegExp(r'''pixiv\.context\.token\s*=\s*["']([^"']+)["']''')
        .firstMatch(source);
    if (legacy != null) return legacy.group(1);
  }
  return null;
}

List<String> _userWorkIds(Map<String, dynamic> json) {
  final body = json['body'];
  if (body is! Map) return const [];
  final ids = <String>[];
  final seen = <String>{};
  for (final key in const ['illusts', 'manga']) {
    final raw = body[key];
    Iterable<String> found = const [];
    if (raw is Map) {
      found = raw.keys.map((item) => item.toString());
    } else if (raw is List) {
      found = [
        for (final item in raw)
          if (item is Map)
            (item['id'] ?? item['illustId'] ?? '').toString()
          else
            item.toString(),
      ];
    }
    for (final id in found) {
      if (id.isNotEmpty && seen.add(id)) ids.add(id);
    }
  }
  ids.sort((a, b) {
    final left = int.tryParse(a) ?? 0;
    final right = int.tryParse(b) ?? 0;
    return right.compareTo(left);
  });
  return ids;
}

String _extractMessage(Object? decoded) {
  if (decoded is Map) {
    final message = decoded['message'] ?? decoded['error'] ?? '';
    return _plainText(message.toString());
  }
  return '';
}

String _plainText(String value) => value
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

PixivException _errorFor(
  String rawMessage, {
  int? statusCode,
  String? contextMessage,
}) {
  final message = _plainText(rawMessage);
  final lower = message.toLowerCase();
  final needsLogin =
      lower.contains('login') ||
      lower.contains('sign in') ||
      message.contains('ログイン') ||
      message.contains('登录') ||
      message.contains('登入');
  final premium =
      lower.contains('premium') ||
      message.contains('プレミアム') ||
      message.contains('会员');
  String friendly;
  if (premium) {
    friendly = '这项排序或筛选仅对 pixiv Premium 开放，请换一个选项。';
  } else if (needsLogin) {
    friendly = '此内容需要登录 pixiv 后查看。';
  } else if (statusCode == 404) {
    friendly = '没有找到这个作品，它可能已被删除或设为私密。';
  } else if (statusCode == 429) {
    friendly = '请求太频繁了，请稍等片刻再试。';
  } else if (statusCode == 403) {
    friendly = 'pixiv 拒绝了这次请求，请稍后重试或重新登录。';
  } else if (message.isNotEmpty) {
    friendly = 'pixiv 返回：$message';
  } else if (contextMessage != null) {
    friendly = '$contextMessage（HTTP ${statusCode ?? '未知'}），请稍后重试。';
  } else {
    friendly = '请求失败（HTTP ${statusCode ?? '未知'}），请稍后重试。';
  }
  return PixivException(
    friendly,
    needsLogin: needsLogin,
    premiumRequired: premium,
    statusCode: statusCode,
  );
}
