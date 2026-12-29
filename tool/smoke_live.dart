import 'dart:io';

import 'package:tr_pixiv/core/services/network_proxy.dart';
import 'package:tr_pixiv/data/models.dart';
import 'package:tr_pixiv/data/pixiv_client.dart';
import 'package:tr_pixiv/data/ugoira_codec.dart';

/// 手动运行的真实接口冒烟测试。需要可访问 pixiv 的网络。
///
/// `dart run tool/smoke_live.dart --proxy http://127.0.0.1:7897 --encode-ugoira`
Future<void> main(List<String> args) async {
  final proxyIndex = args.indexOf('--proxy');
  final proxy = proxyIndex >= 0 && proxyIndex + 1 < args.length
      ? normalizeProxyUrl(args[proxyIndex + 1])
      : null;
  final encodeUgoira = args.contains('--encode-ugoira');
  final client = PixivClient()..setProxy(proxy);
  try {
    final ranking = await client.fetchRanking(mode: RankingMode.daily, page: 1);
    _check(
      'ranking',
      ranking.items.isNotEmpty,
      '${ranking.items.length}, hasMore=${ranking.hasMore}',
    );
    final rankFirst = ranking.items.first;
    stdout.writeln(
      '  first: ${rankFirst.id} ${rankFirst.displayTitle} '
      'pages=${rankFirst.pageCount} views=${rankFirst.viewCount}',
    );

    final search = await client.search(
      const SearchQuery(keyword: 'オリジナル', page: 1),
    );
    _check(
      'search',
      search.items.isNotEmpty,
      '${search.items.length}/${search.total}, related=${search.relatedTags.length}',
    );
    stdout.writeln(
      '  first: ${search.items.first.id} ${search.items.first.displayTitle}',
    );
    stdout.writeln(
      '  related sample: ${search.relatedTags.take(5).join(', ')}',
    );

    final suggestions = await client.autocomplete('星');
    _check('autocomplete', suggestions.isNotEmpty, '${suggestions.length}');
    stdout.writeln(
      '  suggestions: ${suggestions.take(4).map((s) => '${s.tag}→${s.translation ?? '-'}').join(' | ')}',
    );

    final detail = await client.fetchArtwork(search.items.first.id);
    _check(
      'detail',
      detail.artwork.id.isNotEmpty,
      '${detail.tags.length} tags',
    );
    stdout.writeln(
      '  title=${detail.artwork.displayTitle} author=${detail.artwork.displayAuthor} '
      'caption="${detail.caption.replaceAll('\n', ' ')}"',
    );
    final pages = await client.fetchPages(detail.artwork.id);
    _check(
      'pages',
      pages.isNotEmpty,
      '${pages.length}, first=${pages.first.original}',
    );

    final profile = await client.fetchUserProfile(detail.artwork.authorId);
    _check(
      'user profile',
      profile.id == detail.artwork.authorId && profile.name.isNotEmpty,
      '${profile.displayName}, followed=${profile.isFollowed}, '
          'following=${profile.followingCount}',
    );
    final userWorks = await client.fetchUserWorks(
      profile.id,
      offset: 0,
      limit: 12,
    );
    _check(
      'user works',
      userWorks.total > 0 && userWorks.items.isNotEmpty,
      '${userWorks.items.length}/${userWorks.total}, '
          'types=${userWorks.items.map((item) => item.type.name).toSet().join(',')}',
    );

    final ugoiraSearch = await client.search(
      const SearchQuery(keyword: 'うごイラ', page: 1, type: SearchType.ugoira),
    );
    _check(
      'ugoira search',
      ugoiraSearch.items.isNotEmpty,
      '${ugoiraSearch.items.length}/${ugoiraSearch.total}',
    );
    final ugoira = ugoiraSearch.items.first;
    _check(
      'ugoira result type',
      ugoira.isUgoira,
      'type=${ugoira.type} id=${ugoira.id}',
    );
    final meta = await client.fetchUgoiraMeta(ugoira.id);
    _check(
      'ugoira meta',
      meta.frames.isNotEmpty && meta.zipUrl.isNotEmpty,
      '${meta.frames.length} frames, ${meta.totalDurationMs} ms',
    );
    stdout.writeln('  meta zip: ${meta.zipUrl}');

    if (args.contains('--skip-download')) {
      stdout.writeln(
        'SKIP ugoira archive/image download (pass without --skip-download to test it)',
      );
      stdout.writeln('LIVE SMOKE OK');
      return;
    }

    var lastPercent = -1;
    final zipBytes = await client.downloadBytes(
      meta.zipUrl,
      maxBytes: 160 * 1024 * 1024,
      onProgress: (received, total) {
        if (total == null || total <= 0) return;
        final percent = (received * 100 / total).floor();
        if (percent >= lastPercent + 20) {
          lastPercent = percent;
          stdout.writeln('  downloading ugoira: $percent% ($received/$total)');
        }
      },
    );
    stdout.writeln('  downloaded zip: ${zipBytes.length} bytes');
    final package = decodeUgoiraArchive(
      UgoiraArchiveRequest(
        artworkId: ugoira.id,
        zipBytes: zipBytes,
        frames: meta.frames,
      ),
    );
    _check(
      'ugoira decode',
      package.frameCount == meta.frames.length && package.width > 0,
      '${package.width}x${package.height}, ${package.frameCount} frames, '
          '${package.totalDurationMs} ms',
    );

    if (encodeUgoira) {
      final watch = Stopwatch()..start();
      final webp = encodeUgoiraAnimation(
        UgoiraEncodeRequest(
          frames: package.frames
              .map((frame) => frame.bytes)
              .toList(growable: false),
          delaysMs: package.frames
              .map((frame) => frame.delayMs)
              .toList(growable: false),
          format: UgoiraOutputFormat.webp,
          quality: 80,
        ),
      );
      _check(
        'ugoira webp',
        webp.length > 12 &&
            String.fromCharCodes(webp.sublist(0, 4)) == 'RIFF' &&
            String.fromCharCodes(webp.sublist(8, 12)) == 'WEBP',
        '${webp.length} bytes in ${watch.elapsedMilliseconds} ms',
      );
    }
    stdout.writeln('LIVE SMOKE OK');
  } finally {
    client.close();
  }
}

void _check(String name, bool condition, String detail) {
  stdout.writeln('[${condition ? 'OK' : 'FAIL'}] $name: $detail');
  if (!condition) {
    throw StateError('Live smoke check failed: $name');
  }
}
