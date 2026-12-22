import 'dart:typed_data';

import 'package:tr_pixiv/data/models.dart';
import 'package:tr_pixiv/data/pixiv_client.dart';

import 'fixtures.dart';

class FakePixivApi implements PixivApi {
  FakePixivApi({
    this.ugoira = false,
    this.autocompleteSuggestions = const [
      TagSuggestion(tag: '星降る夜', translation: '星降之夜'),
      TagSuggestion(tag: '星屑', translation: '星屑'),
    ],
  });

  String? sessionId;
  String? proxyUrl;
  bool ugoira;
  List<TagSuggestion> autocompleteSuggestions;
  final List<int> rankingPages = [];
  final List<RankingMode> rankingModes = [];
  int recommendedCalls = 0;
  final List<SearchQuery> searchQueries = [];
  final List<int> followingPages = [];
  final List<bool> followingIncludeR18 = [];
  final List<String> userProfileIds = [];
  final List<String> userWorksRequests = [];
  final List<String> followedUsers = [];
  final List<String> unfollowedUsers = [];
  final List<String> artworkIds = [];
  final Set<String> bookmarkedArtworks = {};
  final Set<String> likedArtworks = {};
  final List<String> autocompleteWords = [];
  int validateCalls = 0;
  int closeCalls = 0;
  bool validateResult = true;
  String? rankingError;
  String? recommendedError;
  String? searchError;
  String? artworkError;
  String? followingError;
  String? userProfileError;
  String? userWorksError;
  String? followError;
  String? unfollowError;
  bool isUserFollowed = false;

  @override
  void setSessionId(String? value) {
    sessionId = value;
  }

  @override
  void setProxy(String? proxyUrl) {
    this.proxyUrl = proxyUrl;
  }

  @override
  Future<ArtworkFeed> fetchRanking({
    required RankingMode mode,
    required int page,
  }) async {
    rankingModes.add(mode);
    rankingPages.add(page);
    if (rankingError != null) throw PixivException(rankingError!);
    return ArtworkFeed(
      items: [sampleArtwork(id: '${2000 + page}')],
      total: null,
      hasMore: false,
    );
  }

  @override
  Future<ArtworkFeed> fetchRecommended() async {
    recommendedCalls++;
    if (recommendedError != null) throw PixivException(recommendedError!);
    return ArtworkFeed(
      items: [sampleArtwork(id: '2500')],
      total: null,
      hasMore: false,
    );
  }

  @override
  Future<ArtworkFeed> search(SearchQuery query) async {
    searchQueries.add(query);
    if (searchError != null) throw PixivException(searchError!);
    // 测试固定返回一页两条结果，避免短内容在假数据上无限触发自动翻页。
    return ArtworkFeed.fromSearchJson(sampleSearchJson(total: 2), page: 1);
  }

  @override
  Future<ArtworkFeed> fetchFollowing({
    required int page,
    bool includeR18 = false,
  }) async {
    followingPages.add(page);
    followingIncludeR18.add(includeR18);
    if (followingError != null) throw PixivException(followingError!);
    return ArtworkFeed(
      items: [sampleArtwork(id: '${3000 + page}')],
      total: null,
      hasMore: false,
    );
  }

  @override
  Future<UserProfile> fetchUserProfile(String userId) async {
    userProfileIds.add(userId);
    if (userProfileError != null) throw PixivException(userProfileError!);
    return sampleUserProfile(userId: userId, isFollowed: isUserFollowed);
  }

  @override
  Future<UserWorksPage> fetchUserWorks(
    String userId, {
    required int offset,
    int limit = 24,
  }) async {
    userWorksRequests.add('$userId:$offset:$limit');
    if (userWorksError != null) throw PixivException(userWorksError!);
    final all = [
      for (var i = 0; i < 5; i++)
        sampleArtwork(
          id: '${7001 + i}',
          title: '画师作品 ${i + 1}',
          authorId: userId,
          authorName: '灯野',
        ),
    ];
    final slice = all.skip(offset).take(limit).toList();
    final next = offset + slice.length;
    return UserWorksPage(
      items: slice,
      total: all.length,
      nextOffset: next < all.length ? next : null,
    );
  }

  @override
  Future<void> followUser(String userId) async {
    if (followError != null) throw PixivException(followError!);
    followedUsers.add(userId);
    isUserFollowed = true;
  }

  @override
  Future<void> unfollowUser(String userId) async {
    if (unfollowError != null) throw PixivException(unfollowError!);
    unfollowedUsers.add(userId);
    isUserFollowed = false;
  }

  @override
  Future<void> setArtworkBookmark(
    String artworkId, {
    required bool bookmarked,
    String? bookmarkId,
  }) async {
    if (bookmarked) {
      bookmarkedArtworks.add(artworkId);
    } else {
      bookmarkedArtworks.remove(artworkId);
    }
  }

  @override
  Future<void> setArtworkLike(String artworkId, {required bool liked}) async {
    if (liked) {
      likedArtworks.add(artworkId);
    } else {
      likedArtworks.remove(artworkId);
    }
  }

  @override
  Future<List<TagSuggestion>> autocomplete(String word) async {
    autocompleteWords.add(word);
    return autocompleteSuggestions;
  }

  @override
  Future<ArtworkDetail> fetchArtwork(String id) async {
    artworkIds.add(id);
    if (artworkError != null) throw PixivException(artworkError!);
    return ArtworkDetail.fromJson(
      sampleDetailJson(id: id, illustType: ugoira ? 2 : 0),
    );
  }

  @override
  Future<List<ArtworkPageImage>> fetchPages(String id) async => [
    for (final raw in samplePagesJson()['body'] as List)
      ArtworkPageImage.fromJson(Map<String, dynamic>.from(raw as Map)),
  ];

  @override
  Future<UgoiraMeta> fetchUgoiraMeta(String id) async =>
      UgoiraMeta.fromJson(sampleUgoiraMetaJson());

  Uint8List? downloadable;
  int? downloadChunkSize;
  Duration? downloadChunkDelay;
  bool downloadFinished = false;

  @override
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 128 * 1024 * 1024,
    void Function(int received, int? total)? onProgress,
    void Function(Uint8List chunk, int received, int? total)? onChunk,
  }) async {
    final bytes = downloadable;
    if (bytes == null) throw const PixivException('没有可下载的测试动图。');
    downloadFinished = false;
    final size = downloadChunkSize ?? bytes.length;
    if (size > 0 && onChunk != null) {
      for (var start = 0; start < bytes.length; start += size) {
        final end = start + size < bytes.length ? start + size : bytes.length;
        onChunk(
          Uint8List.fromList(bytes.sublist(start, end)),
          end,
          bytes.length,
        );
        if (downloadChunkDelay != null) {
          await Future<void>.delayed(downloadChunkDelay!);
        }
      }
    }
    onProgress?.call(bytes.length, bytes.length);
    downloadFinished = true;
    return bytes;
  }

  @override
  Future<bool> validateSession() async {
    validateCalls++;
    return validateResult;
  }

  @override
  void close() {
    closeCalls++;
  }
}
