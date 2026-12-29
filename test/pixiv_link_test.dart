import 'package:flutter_test/flutter_test.dart';
import 'package:tr_pixiv/core/utils/pixiv_link.dart';

void main() {
  group('parsePixivLink', () {
    test('识别常见作品链接', () {
      expect(
        parsePixivLink('https://www.pixiv.net/artworks/12345678')?.artworkId,
        '12345678',
      );
      expect(
        parsePixivLink('https://www.pixiv.net/en/artworks/98765?foo=bar#1')
            ?.artworkId,
        '98765',
      );
      expect(
        parsePixivLink('https://www.pixiv.net/i/456789')?.artworkId,
        '456789',
      );
      expect(
        parsePixivLink(
          'https://www.pixiv.net/member_illust.php?mode=medium&illust_id=24680',
        )?.artworkId,
        '24680',
      );
      expect(parsePixivLink('1234567')?.artworkId, '1234567');
    });

    test('从混有中文、表情与换行的分享文案中提取', () {
      const text = '【pixiv】这幅好好看 😭\nhttps://www.pixiv.net/artworks/778899，推荐！';
      final link = parsePixivLink(text);
      expect(link?.artworkId, '778899');
      expect(link?.canonicalUrl, 'https://www.pixiv.net/artworks/778899');
    });

    test('支持省略协议的链接和末尾标点', () {
      expect(
        parsePixivLink('看这个 pixiv.net/artworks/123456。')?.artworkId,
        '123456',
      );
    });

    test('拒绝非 pixiv 域名、用户链接和无效文本', () {
      expect(
        parsePixivLink('https://evil.example/pixiv.net/artworks/12345'),
        isNull,
      );
      expect(parsePixivLink('https://notpixiv.net/artworks/12345'), isNull);
      expect(parsePixivLink('https://www.pixiv.net/users/12345'), isNull);
      expect(
        parsePixivLink('https://www.pixiv.net/novel/show.php?id=12345'),
        isNull,
      );
      expect(parsePixivLink('hello world'), isNull);
      expect(parsePixivLink(''), isNull);
    });

    test('跳过不支持的 pixiv 链接，继续查找后面的作品链接', () {
      const text =
          'https://www.pixiv.net/users/12345 https://www.pixiv.net/artworks/54321';
      expect(parsePixivLink(text)?.artworkId, '54321');
    });
  });

  test('作品标题会清洗成安全文件名', () {
    expect(safeArtworkFileName('星海 / 少女: "夜"？', '12345'), '星海 少女 夜_12345');
    expect(safeArtworkFileName('   ', '12345'), 'pixiv_12345');
    expect(safeArtworkFileName('a' * 80, '1').length, lessThanOrEqualTo(52));
  });
}
