import 'package:tr_pixiv/data/models.dart';

Map<String, dynamic> sampleArtworkJson({
  String id = '1001',
  String title = '星海の少女',
  int illustType = 0,
  int pageCount = 2,
  int xRestrict = 0,
  String userId = '9001',
  String userName = '灯野',
}) => {
  'id': id,
  'title': title,
  'illustType': illustType,
  'xRestrict': xRestrict,
  'createDate': '2026-01-02T03:04:05+09:00',
  'url': 'https://i.pximg.net/c/540x540_70/img-master/img/2026/01/02/1001_p0_square1200.jpg',
  'tags': ['オリジナル', '星空', '少女'],
  'userId': userId,
  'userName': userName,
  'profileImageUrl':
      'https://i.pximg.net/user-profile/img/2026/01/02/9001_170.jpg',
  'width': 1200,
  'height': 1600,
  'pageCount': pageCount,
  'bookmarkCount': 12345,
  'likeCount': 2345,
  'viewCount': 345678,
  'commentCount': 12,
  'description': '静かな夜の少女。',
};

Map<String, dynamic> sampleSearchJson({int total = 125, int itemCount = 2}) => {
  'error': false,
  'message': '',
  'body': {
    'illustManga': {
      'data': [
        for (var i = 0; i < itemCount; i++)
          sampleArtworkJson(id: '${1001 + i}', title: '星海の少女 $i'),
      ],
      'total': total,
    },
    'relatedTags': ['星空', 'オリジナル', '夜景'],
  },
};

Map<String, dynamic> sampleRankingJson() => {
  'contents': [
    {
      'illust_id': 2001,
      'title': '朝焼けの街',
      'illust_type': '0',
      'create_date': '2026年01月02日 12:00',
      'url': 'https://i.pximg.net/c/240x480/img-master/img/2026/01/02/2001_p0_master1200.jpg',
      'user_name': '朝凪',
      'user_id': '8001',
      'profile_img':
          'https://i.pximg.net/user-profile/img/2026/01/02/8001_170.jpg',
      'illust_metrics': {'view': 42100, 'bookmark': 5678, 'like': 999},
      'width': 1800,
      'height': 1100,
      'illust_page_count': '2',
      'view_count': 42100,
      'tags': ['風景', '朝焼け'],
      'rank': 1,
    },
  ],
  'next': 2,
  'date': '2026-01-02',
};

Map<String, dynamic> sampleFollowingJson({
  bool isLastPage = false,
  List<String> ids = const ['502', '501'],
}) => {
  'error': false,
  'message': '',
  'body': {
    'page': {
      'ids': [for (final id in ids) int.parse(id)],
      'isLastPage': isLastPage,
      'tags': <String>[],
    },
    'thumbnails': {
      // 故意倒序存放，客户端应按 page.ids 的顺序排列。
      'illust': [
        for (final id in ids.reversed)
          sampleArtworkJson(id: id, title: '关注新作 $id'),
      ],
    },
  },
};

Map<String, dynamic> sampleUserProfileJson({
  String userId = '9001',
  String name = '灯野',
  bool isFollowed = false,
}) => {
  'error': false,
  'message': '',
  'body': {
    'userId': userId,
    'name': name,
    'pixivId': 'hidano',
    'image': 'https://i.pximg.net/user-profile/img/2026/01/02/9001_170.jpg',
    'imageBig': 'https://i.pximg.net/user-profile/img/2026/01/02/9001_170.jpg',
    'premium': false,
    'isFollowed': isFollowed,
    'isMypixiv': false,
    'isBlocking': false,
    'following': 50,
    'mypixivCount': 2,
    'comment': '星と夜の風景を描いています。',
    'webpage': 'https://example.com/hidano',
  },
};

Map<String, dynamic> sampleProfileAllJson({
  List<String> illusts = const ['7001', '7002'],
  List<String> manga = const ['7003'],
}) => {
  'error': false,
  'message': '',
  'body': {
    'illusts': {for (final id in illusts) id: null},
    'manga': {for (final id in manga) id: null},
    'novels': <String, dynamic>{},
  },
};

Map<String, dynamic> sampleUserWorksJson(Iterable<String> ids) => {
  'error': false,
  'message': '',
  'body': {
    'works': {
      for (final id in ids) id: sampleArtworkJson(id: id, title: '画师作品 $id'),
    },
  },
};

Map<String, dynamic> sampleDetailJson({
  String id = '1001',
  int illustType = 0,
}) => {
  'error': false,
  'message': '',
  'body': {
    'illustId': id,
    'illustTitle': '星海の少女',
    'illustComment': '静かな夜の少女。',
    'illustType': illustType,
    'xRestrict': 0,
    'createDate': '2026-01-02T03:04:05+09:00',
    'urls': {
      'thumb': 'https://i.pximg.net/c/250x250_80_a2/img-master/img/2026/01/02/1001_p0_square1200.jpg',
      'small': 'https://i.pximg.net/c/540x540_70/img-master/img/2026/01/02/1001_p0_master1200.jpg',
      'regular': 'https://i.pximg.net/img-master/img/2026/01/02/1001_p0_master1200.jpg',
      'original': 'https://i.pximg.net/img-original/img/2026/01/02/1001_p0.png',
    },
    'tags': {
      'authorId': '9001',
      'tags': [
        {'tag': 'オリジナル', 'translation': '原创', 'romaji': 'orijinaru'},
        {'tag': '星空', 'translation': '星空', 'romaji': 'hoshizora'},
        {'tag': '少女', 'translation': '少女'},
      ],
    },
    'userId': '9001',
    'userName': '灯野',
    'profileImageUrl':
        'https://i.pximg.net/user-profile/img/2026/01/02/9001_170.jpg',
    'width': 1200,
    'height': 1600,
    'pageCount': 2,
    'bookmarkCount': 12345,
    'likeCount': 2345,
    'viewCount': 345678,
    'commentCount': 12,
    'description': '静かな夜の少女。',
  },
};

Map<String, dynamic> samplePagesJson() => {
  'error': false,
  'message': '',
  'body': [
    {
      'urls': {
        'regular': 'https://i.pximg.net/img-master/img/2026/01/02/1001_p0_master1200.jpg',
        'original':
            'https://i.pximg.net/img-original/img/2026/01/02/1001_p0.png',
      },
      'width': 1200,
      'height': 1600,
    },
    {
      'urls': {
        'regular': 'https://i.pximg.net/img-master/img/2026/01/02/1001_p1_master1200.jpg',
        'original':
            'https://i.pximg.net/img-original/img/2026/01/02/1001_p1.png',
      },
      'width': 1200,
      'height': 1600,
    },
  ],
};

Map<String, dynamic> sampleUgoiraMetaJson() => {
  'error': false,
  'message': '',
  'body': {
    'src': 'https://i.pximg.net/img-zip-ugoira/img/2026/01/02/1001_ugoira600x600.jpg',
    'originalSrc': 'https://i.pximg.net/img-zip-ugoira/img/2026/01/02/1001_ugoira1920x1080.zip',
    'mime_type': 'image/jpeg',
    'frames': [
      {'file': '000000.jpg', 'delay': 120},
      {'file': '000001.jpg', 'delay': 80},
    ],
  },
};

Artwork sampleArtwork({
  String id = '1001',
  bool ugoira = false,
  String title = '星海の少女',
  String authorId = '9001',
  String authorName = '灯野',
  int width = 1200,
  int height = 1600,
}) => Artwork(
  id: id,
  title: title,
  authorId: authorId,
  authorName: authorName,
  thumbnailUrl: 'https://i.pximg.net/c/540x540_70/img-master/img/2026/01/02/1001_p0_square1200.jpg',
  authorAvatarUrl: '',
  type: ugoira ? ArtworkType.ugoira : ArtworkType.illustration,
  tags: const ['オリジナル', '星空'],
  width: width,
  height: height,
  pageCount: 1,
  bookmarkCount: 1200,
  viewCount: 42000,
  likeCount: 700,
  commentCount: 3,
  description: '星海',
);

UserProfile sampleUserProfile({
  String userId = '9001',
  String name = '灯野',
  bool isFollowed = false,
}) => UserProfile(
  id: userId,
  name: name,
  avatarUrl: 'https://i.pximg.net/user-profile/img/2026/01/02/9001_170.jpg',
  backgroundUrl: '',
  pixivId: 'hidano',
  comment: '星と夜の風景を描いています。',
  webpage: 'https://example.com/hidano',
  twitterUrl: null,
  isFollowed: isFollowed,
  isBlocking: false,
  isMypixiv: false,
  premium: false,
  followingCount: 50,
  mypixivCount: 2,
);
