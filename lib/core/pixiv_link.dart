/// 从粘贴文本、分享文案或纯作品 ID 中识别 pixiv 作品。
class PixivLink {
  const PixivLink({required this.artworkId, required this.uri});

  final String artworkId;
  final Uri uri;

  String get canonicalUrl => 'https://www.pixiv.net/artworks/$artworkId';

  @override
  String toString() => canonicalUrl;
}

final _linkPattern = RegExp(
  r'(?<![A-Za-z0-9_./-])(?:https?:\/\/)?(?:[\w-]+\.)*pixiv\.net\/[^\s<>"\u3000，。；：！？、）】》」』]+',
  caseSensitive: false,
);
final _numericId = RegExp(r'^\d{4,12}$');
final _artworkPathId = RegExp(r'^\d+$');
final _trailingPunctuation = RegExp(r'[.,;:!?，。；：！？、）】》」』]+$');

/// 返回文本里的第一个 pixiv 作品链接；无法识别时返回 null。
///
/// 支持：
/// - `https://www.pixiv.net/artworks/123456`
/// - 带语言前缀、查询串或分享尾巴的作品链接
/// - `https://www.pixiv.net/i/123456`
/// - `member_illust.php?mode=medium&illust_id=123456`
/// - 纯数字作品 ID
PixivLink? parsePixivLink(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return null;
  if (_numericId.hasMatch(text)) {
    return PixivLink(
      artworkId: text,
      uri: Uri.parse('https://www.pixiv.net/artworks/$text'),
    );
  }

  for (final match in _linkPattern.allMatches(text)) {
    var candidate = match.group(0)!;
    while (true) {
      final cleaned = candidate.replaceFirst(_trailingPunctuation, '');
      if (cleaned == candidate) break;
      candidate = cleaned;
    }
    if (!candidate.toLowerCase().startsWith('http')) {
      candidate = 'https://$candidate';
    }
    final uri = Uri.tryParse(candidate);
    if (uri == null) continue;
    final link = _fromUri(uri);
    if (link != null) return link;
  }
  return null;
}

PixivLink? _fromUri(Uri uri) {
  final host = uri.host.toLowerCase();
  if (host != 'pixiv.net' && !host.endsWith('.pixiv.net')) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;

  final segments = uri.pathSegments
      .map((segment) => segment.trim())
      .where((segment) => segment.isNotEmpty)
      .toList();
  final lower = segments.map((segment) => segment.toLowerCase()).toList();

  for (var i = 0; i < lower.length - 1; i++) {
    if ((lower[i] == 'artworks' || lower[i] == 'i') &&
        _artworkPathId.hasMatch(lower[i + 1])) {
      return _link(lower[i + 1], uri);
    }
  }

  for (final key in const ['illust_id', 'illustId', 'illustID']) {
    final value = uri.queryParameters[key];
    if (value != null && _artworkPathId.hasMatch(value.trim())) {
      return _link(value.trim(), uri);
    }
  }
  return null;
}

PixivLink _link(String artworkId, Uri original) => PixivLink(
  artworkId: artworkId,
  uri: Uri.parse('https://www.pixiv.net/artworks/$artworkId'),
);

/// 把作品标题清洗成可用作文件名的前缀。
String safeArtworkFileName(String title, String id, {int maxTitleLength = 48}) {
  var safe = title
      .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t？：＊／＼＂＜＞｜]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (safe.length > maxTitleLength) {
    safe = safe.substring(0, maxTitleLength).trim();
  }
  if (safe.isEmpty) safe = 'pixiv';
  return '${safe}_$id';
}
