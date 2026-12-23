/// 应用的数据模型与 pixiv 网页接口响应解析。
///
/// pixiv 的网页接口偶尔会调整字段名，这里的解析刻意保持宽容：核心字段
/// 缺失时给出安全的默认值，并能同时解析搜索接口和排行榜接口的画作格式。
library;

enum RankingMode {
  daily('日榜', 'daily', '每天 0 点更新，捕捉当下最受欢迎的插画'),
  weekly('周榜', 'weekly', '一周人气累积，更适合慢慢挑选'),
  monthly('月榜', 'monthly', '月度口碑与完成度的综合体现'),
  rookie('新人', 'rookie', '关注刚刚崭露头角的新人画师');

  const RankingMode(this.label, this.apiValue, this.description);
  final String label;
  final String apiValue;
  final String description;
}

enum ArtworkType { illustration, manga, ugoira }

enum SearchOrder {
  newest('最新', 'date_d'),
  oldest('最早', 'date'),
  popular('热门', 'popular_d');

  const SearchOrder(this.label, this.apiValue);
  final String label;
  final String apiValue;
}

enum SearchMatch {
  tag('标签', 's_tag_full', '完整匹配标签'),
  title('标题 / 简介', 's_tc', '搜索标题与作品说明'),
  partial('部分标签', 's_tag', '匹配包含关键词的标签');

  const SearchMatch(this.label, this.apiValue, this.description);
  final String label;
  final String apiValue;
  final String description;
}

enum SearchType {
  all('全部', 'artworks', 'all'),
  illustration('插画', 'illustrations', 'illust'),
  ugoira('动图', 'illustrations', 'ugoira'),
  manga('漫画', 'manga', 'manga');

  const SearchType(this.label, this.endpoint, this.apiValue);
  final String label;
  final String endpoint;
  final String apiValue;
}

enum ContentRating {
  safe('全年龄', 'safe'),
  r18('R-18', 'r18');

  const ContentRating(this.label, this.apiValue);
  final String label;
  final String apiValue;
}

class SearchQuery {
  const SearchQuery({
    required this.keyword,
    required this.page,
    this.order = SearchOrder.newest,
    this.match = SearchMatch.tag,
    this.type = SearchType.all,
    this.rating = ContentRating.safe,
  });

  final String keyword;
  final int page;
  final SearchOrder order;
  final SearchMatch match;
  final SearchType type;
  final ContentRating rating;

  SearchQuery copyWith({
    String? keyword,
    int? page,
    SearchOrder? order,
    SearchMatch? match,
    SearchType? type,
    ContentRating? rating,
  }) => SearchQuery(
    keyword: keyword ?? this.keyword,
    page: page ?? this.page,
    order: order ?? this.order,
    match: match ?? this.match,
    type: type ?? this.type,
    rating: rating ?? this.rating,
  );
}

class Artwork {
  const Artwork({
    required this.id,
    required this.title,
    required this.authorId,
    required this.authorName,
    required this.thumbnailUrl,
    required this.authorAvatarUrl,
    required this.type,
    required this.tags,
    required this.width,
    required this.height,
    required this.pageCount,
    required this.bookmarkCount,
    required this.viewCount,
    required this.likeCount,
    required this.commentCount,
    required this.description,
    this.xRestrict = 0,
    this.createDate,
  });

  factory Artwork.fromJson(Map<String, dynamic> json) {
    final metrics = _map(json['illust_metrics']);
    final tags = <String>[];
    final rawTags = json['tags'];
    if (rawTags is List) {
      for (final item in rawTags) {
        if (item is String && item.trim().isNotEmpty) {
          tags.add(item.trim());
        } else if (item is Map) {
          final name = _text(item['tag'] ?? item['name']);
          if (name.isNotEmpty) tags.add(name);
        }
      }
    } else if (rawTags is Map) {
      final nested = rawTags['tags'];
      if (nested is List) {
        for (final item in nested) {
          if (item is Map) {
            final name = _text(item['tag'] ?? item['name']);
            if (name.isNotEmpty) tags.add(name);
          } else if (item is String && item.isNotEmpty) {
            tags.add(item);
          }
        }
      }
    }

    return Artwork(
      id: _text(json['id'] ?? json['illust_id'] ?? json['illustId']),
      title: _text(json['title'] ?? json['illustTitle']).trim(),
      authorId: _text(json['userId'] ?? json['user_id'] ?? json['authorId']),
      authorName: _text(
        json['userName'] ?? json['user_name'] ?? json['authorName'],
      ),
      thumbnailUrl: _absoluteUrl(
        _text(json['url'] ?? json['thumbnailUrl'] ?? json['thumbnail']),
      ),
      authorAvatarUrl: _absoluteUrl(
        _text(json['profileImageUrl'] ?? json['profile_img'] ?? json['avatar']),
      ),
      type: switch (_int(
        json['illustType'] ?? json['illust_type'] ?? json['type'],
      )) {
        2 => ArtworkType.ugoira,
        1 => ArtworkType.manga,
        _ => ArtworkType.illustration,
      },
      tags: List.unmodifiable(tags),
      width: _int(json['width']),
      height: _int(json['height']),
      pageCount: _positive(
        _int(
          json['pageCount'] ?? json['page_count'] ?? json['illust_page_count'],
        ),
        1,
      ),
      bookmarkCount: _int(
        json['bookmarkCount'] ??
            metrics['bookmark'] ??
            metrics['bookmarkCount'],
      ),
      viewCount: _int(
        json['viewCount'] ??
            metrics['view'] ??
            metrics['viewCount'] ??
            json['view_count'],
      ),
      likeCount: _int(
        json['likeCount'] ?? metrics['like'] ?? metrics['likeCount'],
      ),
      commentCount: _int(json['commentCount'] ?? metrics['comment']),
      description: _plainDescription(
        _text(json['description'] ?? json['caption']),
      ),
      xRestrict: _int(
        json['xRestrict'] ??
            json['x_restrict'] ??
            _map(json['illust_content_type'])['sexual'],
      ),
      createDate:
          DateTime.tryParse(_text(json['createDate'] ?? json['create_date'])) ??
          _parsePixivDateText(_text(json['date'])),
    );
  }

  final String id;
  final String title;
  final String authorId;
  final String authorName;
  final String thumbnailUrl;
  final String authorAvatarUrl;
  final ArtworkType type;
  final List<String> tags;
  final int width;
  final int height;
  final int pageCount;
  final int bookmarkCount;
  final int viewCount;
  final int likeCount;
  final int commentCount;
  final String description;
  final int xRestrict;
  final DateTime? createDate;

  bool get isUgoira => type == ArtworkType.ugoira;
  bool get isManga => type == ArtworkType.manga;
  String get displayTitle => title.isEmpty ? '无题' : title;
  String get displayAuthor => authorName.isEmpty ? '未知画师' : authorName;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'userId': authorId,
    'userName': authorName,
    'url': thumbnailUrl,
    'profileImageUrl': authorAvatarUrl,
    'illustType': type.index,
    'tags': tags,
    'width': width,
    'height': height,
    'pageCount': pageCount,
    'bookmarkCount': bookmarkCount,
    'viewCount': viewCount,
    'likeCount': likeCount,
    'commentCount': commentCount,
    'description': description,
    'xRestrict': xRestrict,
    if (createDate != null) 'createDate': createDate!.toIso8601String(),
  };
}

class ArtworkFeed {
  const ArtworkFeed({
    required this.items,
    required this.total,
    required this.hasMore,
    this.relatedTags = const [],
  });

  final List<Artwork> items;
  final int? total;
  final bool hasMore;
  final List<String> relatedTags;

  static ArtworkFeed fromSearchJson(
    Map<String, dynamic> json, {
    required int page,
  }) {
    final body = _map(json['body']);
    final container = _searchContainer(body);
    final rawItems = container['data'];
    final items = <Artwork>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final artwork = Artwork.fromJson(Map<String, dynamic>.from(raw));
        if (artwork.id.isNotEmpty) items.add(artwork);
      }
    }
    final total = container['total'] == null ? null : _int(container['total']);
    final relatedTags = <String>[];
    final seen = <String>{};
    final rawRelated = body['relatedTags'];
    if (rawRelated is List) {
      for (final item in rawRelated) {
        final tag = item is Map
            ? _text(item['tag'] ?? item['name'] ?? item['word'])
            : _text(item);
        if (tag.isNotEmpty && seen.add(tag)) relatedTags.add(tag);
      }
    }
    final bool hasMore;
    if (items.isEmpty) {
      hasMore = false;
    } else if (total != null && total > 0) {
      hasMore = page * items.length < total;
    } else {
      hasMore = items.length >= 50;
    }
    return ArtworkFeed(
      items: List.unmodifiable(items),
      total: total,
      hasMore: hasMore,
      relatedTags: List.unmodifiable(relatedTags),
    );
  }

  static ArtworkFeed fromRankingJson(
    Map<String, dynamic> json, {
    required int page,
  }) {
    final rawItems = json['contents'];
    final items = <Artwork>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final artwork = Artwork.fromJson(Map<String, dynamic>.from(raw));
        if (artwork.id.isNotEmpty) items.add(artwork);
      }
    }
    final next = json['next'];
    final hasMore =
        items.isNotEmpty &&
        next != null &&
        next != false &&
        next.toString() != '0' &&
        next.toString().toLowerCase() != 'false';
    return ArtworkFeed(
      items: List.unmodifiable(items),
      total: null,
      hasMore: hasMore,
    );
  }

  /// 解析 pixiv 的推荐作品接口。
  static ArtworkFeed fromRecommendedJson(Map<String, dynamic> json) {
    final body = _map(json['body']);
    final rawThumbnails = _map(body['thumbnails'])['illust'];
    final artworksById = <String, Artwork>{};
    final thumbnailOrder = <String>[];
    final rawArtworkItems = rawThumbnails is List
        ? rawThumbnails
        : rawThumbnails is Map
        ? rawThumbnails.values.toList()
        : const <Object?>[];
    for (final raw in rawArtworkItems) {
      if (raw is! Map) continue;
      final artwork = Artwork.fromJson(Map<String, dynamic>.from(raw));
      if (artwork.id.isEmpty || artworksById.containsKey(artwork.id)) continue;
      artworksById[artwork.id] = artwork;
      thumbnailOrder.add(artwork.id);
    }

    final items = <Artwork>[];
    final seen = <String>{};
    final rawRecommendations = body['recommendedIllusts'];
    if (rawRecommendations is List) {
      for (final raw in rawRecommendations) {
        if (raw is! Map) continue;
        final id = _text(raw['illustId'] ?? raw['id']);
        final artwork = artworksById[id];
        if (artwork != null && seen.add(id)) items.add(artwork);
      }
    }
    for (final id in thumbnailOrder) {
      final artwork = artworksById[id]!;
      if (seen.add(id)) items.add(artwork);
    }

    return ArtworkFeed(
      items: List.unmodifiable(items),
      total: null,
      hasMore: false,
    );
  }

  /// 解析「关注的新作」接口。
  ///
  /// 网页端返回 `body.page.ids`、`body.page.isLastPage` 和
  /// `body.thumbnails.illust`；同时兼容部分改版使用的 `illusts` 列表/Map。
  static ArtworkFeed fromFollowingJson(
    Map<String, dynamic> json, {
    required int page,
  }) {
    final body = _map(json['body']);
    final pageInfo = _map(body['page']);
    final parsedById = <String, Artwork>{};

    void addList(Object? raw) {
      if (raw is! List) return;
      for (final item in raw) {
        if (item is! Map) continue;
        final artwork = Artwork.fromJson(Map<String, dynamic>.from(item));
        if (artwork.id.isNotEmpty) parsedById[artwork.id] = artwork;
      }
    }

    void addIds(Object? raw) {
      if (raw is! List) return;
      for (final item in raw) {
        if (item is! Map) continue;
        final artwork = Artwork.fromJson(Map<String, dynamic>.from(item));
        if (artwork.id.isNotEmpty) parsedById[artwork.id] = artwork;
      }
    }

    final thumbnails = _map(body['thumbnails']);
    final rawIllust = thumbnails['illust'] ?? body['illusts'];
    if (rawIllust is List) {
      addList(rawIllust);
    } else if (rawIllust is Map) {
      if (rawIllust['data'] is List) {
        addList(rawIllust['data']);
      } else {
        rawIllust.values.forEach(addIds);
      }
    }
    final illustManga = _map(body['illustManga']);
    if (parsedById.isEmpty) addList(illustManga['data']);

    final items = <Artwork>[];
    final seen = <String>{};
    addIds(pageInfo['ids']);
    final rawIds = pageInfo['ids'];
    if (rawIds is List) {
      for (final raw in rawIds) {
        final id = _text(raw);
        final artwork = parsedById[id];
        if (artwork != null && seen.add(id)) items.add(artwork);
      }
    }
    for (final artwork in parsedById.values) {
      if (seen.add(artwork.id)) items.add(artwork);
    }

    final bool hasMore;
    if (pageInfo['isLastPage'] is bool) {
      hasMore = items.isNotEmpty && !(pageInfo['isLastPage'] as bool);
    } else {
      final next = body['next'] ?? pageInfo['next'] ?? json['next'];
      hasMore =
          items.isNotEmpty &&
          next != null &&
          next != false &&
          next.toString() != '0' &&
          next.toString().toLowerCase() != 'false';
    }
    final total = body['total'] == null ? null : _int(body['total']);
    return ArtworkFeed(
      items: List.unmodifiable(items),
      total: total == null || total <= 0 ? null : total,
      hasMore: hasMore,
    );
  }
}

Map<String, dynamic> _searchContainer(Map<String, dynamic> body) {
  for (final key in const [
    'illustManga',
    'illustrations',
    'illust',
    'manga',
    'novels',
  ]) {
    final value = body[key];
    if (value is Map && (value['data'] is List || value['total'] != null)) {
      return Map<String, dynamic>.from(value);
    }
  }
  for (final value in body.values) {
    if (value is Map && value['data'] is List) {
      return Map<String, dynamic>.from(value);
    }
  }
  return const {};
}

class ArtworkTag {
  const ArtworkTag({required this.name, this.translation, this.romaji});

  factory ArtworkTag.fromJson(Map<String, dynamic> json) => ArtworkTag(
    name: _text(json['tag'] ?? json['name']),
    translation: _nonEmptyText(json['translation']),
    romaji: _nonEmptyText(json['romaji']),
  );

  final String name;
  final String? translation;
  final String? romaji;

  String get displayName {
    final translated = translation?.trim();
    if (translated == null || translated.isEmpty || translated == name) {
      return name;
    }
    return '$name · $translated';
  }
}

class ArtworkDetail {
  const ArtworkDetail({
    required this.artwork,
    required this.tags,
    required this.caption,
    required this.originalUrl,
    required this.regularUrl,
    this.seriesTitle,
    this.bookmarkId,
    this.isBookmarked = false,
    this.isLiked = false,
  });

  factory ArtworkDetail.fromJson(Map<String, dynamic> json) {
    final body = _map(json['body']);
    final urls = _map(body['urls']);
    final rawTagBox = _map(body['tags']);
    final tags = <ArtworkTag>[];
    final rawTags = rawTagBox['tags'];
    if (rawTags is List) {
      for (final raw in rawTags) {
        if (raw is! Map) continue;
        final tag = ArtworkTag.fromJson(Map<String, dynamic>.from(raw));
        if (tag.name.isNotEmpty) tags.add(tag);
      }
    }
    // userIllusts 按作品 ID 索引，当前作品还可能是 null。
    final userId = _text(body['userId'] ?? body['user_id']);
    final ownWork = _map(_map(body['userIllusts'])[userId]);
    var avatar =
        _nonEmptyText(body['profileImageUrl']) ??
        _nonEmptyText(body['profile_img']) ??
        _nonEmptyText(body['avatar']) ??
        _nonEmptyText(ownWork['profileImageUrl']);
    if (avatar == null && userId.isNotEmpty) {
      for (final work in _map(body['userIllusts']).values) {
        if (work is! Map || _text(work['userId']) != userId) continue;
        avatar = _nonEmptyText(work['profileImageUrl']);
        if (avatar != null) break;
      }
    }
    final artwork = Artwork.fromJson({
      ...body,
      'tags': tags.map((t) => t.name).toList(),
      'url': urls['regular'] ?? urls['small'] ?? urls['original'] ?? '',
      'profileImageUrl': avatar,
    });
    final bookmarkData = _map(body['bookmarkData']);
    final bookmarkId = _nonEmptyText(
      bookmarkData['id'] ??
          bookmarkData['bookmarkId'] ??
          bookmarkData['bookmark_id'],
    );
    final likeData = body['likeData'];
    return ArtworkDetail(
      artwork: artwork,
      tags: List.unmodifiable(tags),
      caption: _plainDescription(
        _text(body['description'] ?? body['illustComment'] ?? body['caption']),
      ),
      originalUrl: _absoluteUrl(_text(urls['original'])),
      regularUrl: _absoluteUrl(
        _text(urls['regular'] ?? urls['small'] ?? urls['original']),
      ),
      seriesTitle: _nonEmptyText(_map(body['seriesNavData'])['title']),
      bookmarkId: bookmarkId,
      isBookmarked: bookmarkId != null || body['isBookmarked'] == true,
      isLiked:
          body['isLiked'] == true ||
          likeData == true ||
          (likeData is Map && likeData.isNotEmpty),
    );
  }

  final Artwork artwork;
  final List<ArtworkTag> tags;
  final String caption;
  final String originalUrl;
  final String regularUrl;
  final String? seriesTitle;
  final String? bookmarkId;
  final bool isBookmarked;
  final bool isLiked;
}

/// 画师（用户）主页资料，对应 `/ajax/user/{id}?full=1`。
class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.avatarUrl,
    required this.backgroundUrl,
    required this.pixivId,
    required this.comment,
    required this.webpage,
    required this.twitterUrl,
    required this.isFollowed,
    required this.isBlocking,
    required this.isMypixiv,
    required this.premium,
    required this.followingCount,
    required this.mypixivCount,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final body = _map(json['body']);
    final social = body['social'];
    String? socialUrl;
    if (social is List) {
      for (final item in social) {
        if (item is! Map) continue;
        final url = _text(item['url']).trim();
        if (url.isNotEmpty) {
          socialUrl = url;
          break;
        }
      }
    }
    return UserProfile(
      id: _text(body['userId'] ?? body['id']).trim(),
      name: _text(body['name'] ?? body['userName']).trim(),
      avatarUrl: _absoluteUrl(
        _nonEmptyText(body['imageBig']) ??
            _nonEmptyText(body['image']) ??
            _text(body['profileImageUrl']),
      ),
      backgroundUrl: _absoluteUrl(_text(body['background'])),
      pixivId: _nonEmptyText(body['pixivId']),
      comment: _plainDescription(
        _text(body['comment'] ?? body['commentHtml'] ?? body['description']),
      ),
      webpage: _nonEmptyText(body['webpage'] ?? socialUrl),
      twitterUrl: _nonEmptyText(body['twitterUrl']),
      isFollowed: body['isFollowed'] == true,
      isBlocking: body['isBlocking'] == true,
      isMypixiv: body['isMypixiv'] == true,
      premium: body['premium'] == true,
      followingCount: _int(body['following']),
      mypixivCount: _int(body['mypixivCount']),
    );
  }

  final String id;
  final String name;
  final String avatarUrl;
  final String backgroundUrl;
  final String? pixivId;
  final String comment;
  final String? webpage;
  final String? twitterUrl;
  final bool isFollowed;
  final bool isBlocking;
  final bool isMypixiv;
  final bool premium;
  final int followingCount;
  final int mypixivCount;

  String get displayName => name.isEmpty ? '未知画师' : name;

  UserProfile copyWith({bool? isFollowed, bool? isBlocking}) => UserProfile(
    id: id,
    name: name,
    avatarUrl: avatarUrl,
    backgroundUrl: backgroundUrl,
    pixivId: pixivId,
    comment: comment,
    webpage: webpage,
    twitterUrl: twitterUrl,
    isFollowed: isFollowed ?? this.isFollowed,
    isBlocking: isBlocking ?? this.isBlocking,
    isMypixiv: isMypixiv,
    premium: premium,
    followingCount: followingCount,
    mypixivCount: mypixivCount,
  );
}

/// 画师公开作品的一页。`profile/all` 给作品 ID，`profile/illusts` 批量取详情。
class UserWorksPage {
  const UserWorksPage({
    required this.items,
    required this.total,
    required this.nextOffset,
  });

  final List<Artwork> items;
  final int total;
  final int? nextOffset;

  bool get hasMore => nextOffset != null;
}

class ArtworkPageImage {
  const ArtworkPageImage({
    required this.width,
    required this.height,
    required this.urls,
  });

  factory ArtworkPageImage.fromJson(Map<String, dynamic> json) {
    final rawUrls = _map(json['urls']);
    return ArtworkPageImage(
      width: _int(json['width']),
      height: _int(json['height']),
      urls: {
        for (final entry in rawUrls.entries)
          if (entry.value is String)
            entry.key: _absoluteUrl(entry.value as String),
      },
    );
  }

  final int width;
  final int height;
  final Map<String, String> urls;

  String get original => urls['original'] ?? regular;
  String get regular => urls['regular'] ?? urls['small'] ?? original;
  String get thumbnail => urls['small'] ?? urls['thumb'] ?? regular;
  bool get hasOriginal => (urls['original'] ?? '').isNotEmpty;
}

class UgoiraFrameInfo {
  const UgoiraFrameInfo({required this.file, required this.delayMs});

  factory UgoiraFrameInfo.fromJson(Map<String, dynamic> json) =>
      UgoiraFrameInfo(
        file: _text(json['file']),
        delayMs: _int(json['delay']).clamp(10, 60000),
      );

  final String file;
  final int delayMs;
}

class UgoiraMeta {
  const UgoiraMeta({
    required this.frames,
    required this.zipUrl,
    required this.previewUrl,
    required this.mimeType,
  });

  factory UgoiraMeta.fromJson(Map<String, dynamic> json) {
    final body = _map(json['body']);
    final frames = <UgoiraFrameInfo>[];
    final raw = body['frames'];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final frame = UgoiraFrameInfo.fromJson(Map<String, dynamic>.from(item));
        if (frame.file.isNotEmpty) frames.add(frame);
      }
    }
    return UgoiraMeta(
      frames: List.unmodifiable(frames),
      zipUrl: _absoluteUrl(
        _text(body['originalSrc'] ?? body['zipUrl'] ?? body['src']),
      ),
      previewUrl: () {
        final src = _absoluteUrl(_text(body['src']));
        return src.toLowerCase().endsWith('.zip') ? '' : src;
      }(),
      mimeType: _text(body['mime_type'] ?? body['mimeType']),
    );
  }

  final List<UgoiraFrameInfo> frames;
  final String zipUrl;
  final String previewUrl;
  final String mimeType;

  int get totalDurationMs =>
      frames.fold(0, (total, frame) => total + frame.delayMs);
}

/// 补全候选。内置精选标签与 pixiv 在线联想共用这个模型。
class TagSuggestion {
  const TagSuggestion({
    required this.tag,
    this.label,
    this.translation,
    this.romaji,
    this.note,
    this.category,
    this.curated = false,
  });

  final String tag;

  /// 内置精选标签的中文短名。
  final String? label;
  final String? translation;
  final String? romaji;
  final String? note;
  final String? category;
  final bool curated;

  String get displayName {
    final candidate = label ?? translation;
    if (candidate == null ||
        candidate.trim().isEmpty ||
        candidate.trim() == tag) {
      return tag;
    }
    return candidate.trim();
  }

  TagSuggestion merge(TagSuggestion other) => TagSuggestion(
    tag: tag,
    label: label ?? other.label,
    translation: translation ?? other.translation,
    romaji: romaji ?? other.romaji,
    note: note ?? other.note,
    category: category ?? other.category,
    curated: curated || other.curated,
  );
}

List<TagSuggestion> parseTagSuggestions(Object? json) {
  List<dynamic>? raw;
  if (json is List) {
    raw = json;
  } else if (json is Map) {
    final body = json['body'] is Map ? json['body'] : json;
    if (body is Map) {
      for (final key in const [
        'candidates',
        'tags',
        'suggestTags',
        'suggestions',
        'words',
        'items',
        'wordList',
      ]) {
        final value = body[key];
        if (value is List) {
          raw = value;
          break;
        }
      }
    }
  }
  if (raw == null) return const [];
  final result = <TagSuggestion>[];
  final seen = <String>{};
  for (final item in raw) {
    String tag = '';
    String? translation;
    String? romaji;
    if (item is String) {
      tag = item.trim();
    } else if (item is Map) {
      final rawTag =
          item['tag'] ??
          item['tag_name'] ??
          item['word'] ??
          item['name'] ??
          item['keyword'] ??
          item['value'];
      tag = rawTag is Map
          ? _text(rawTag['name'] ?? rawTag['tag'] ?? rawTag['word'])
          : _text(rawTag);
      translation = _nonEmptyText(
        item['translation'] ??
            item['tag_translation'] ??
            item['translated_name'] ??
            item['translatedName'] ??
            item['zh'],
      );
      romaji = _nonEmptyText(
        item['romaji'] ?? item['romajiName'] ?? item['reading'],
      );
    }
    tag = tag.trim();
    if (tag.isEmpty || !seen.add(tag)) continue;
    result.add(
      TagSuggestion(tag: tag, translation: translation, romaji: romaji),
    );
  }
  return result;
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const <String, dynamic>{};

String _text(Object? value) => value == null ? '' : value.toString();

String? _nonEmptyText(Object? value) {
  final text = _text(value).trim();
  return text.isEmpty ? null : text;
}

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value.replaceAll(',', '')) ?? 0;
  return 0;
}

int _positive(int value, int fallback) => value > 0 ? value : fallback;

String _absoluteUrl(String value) {
  final trimmed = value.trim();
  if (trimmed.startsWith('//')) return 'https:$trimmed';
  if (trimmed.startsWith('/')) return 'https://www.pixiv.net$trimmed';
  return trimmed;
}

DateTime? _parsePixivDateText(String value) {
  final match = RegExp(
    r'(\d{4})年\s*(\d{1,2})月\s*(\d{1,2})日\s*(\d{1,2}):(\d{2})',
  ).firstMatch(value);
  if (match == null) return null;
  return DateTime(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
  );
}

/// pixiv 的说明字段是受限 HTML（链接、换行等）。只保留纯文本，避免把标签
/// 或实体直接展示给用户。
String _plainDescription(String value) {
  var text = value
      .replaceAll(RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</\s*p\s*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]*>'), '');
  text = text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (match) {
        final code = int.tryParse(match.group(1)!, radix: 16);
        return code == null ? match.group(0)! : String.fromCharCode(code);
      })
      .replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
        final code = int.tryParse(match.group(1)!);
        return code == null ? match.group(0)! : String.fromCharCode(code);
      })
      .replaceAll('&amp;', '&');
  text = text.replaceAll(RegExp(r'[ \t]+\n'), '\n');
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.trim();
}
