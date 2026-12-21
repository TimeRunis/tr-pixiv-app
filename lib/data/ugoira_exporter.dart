import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:super_clipboard/super_clipboard.dart' as sc;

import 'pixiv_client.dart' show PixivException;
import 'ugoira_codec.dart';

/// 把动态 WebP 写入剪贴板。抽出接口，便于测试转发链路而不依赖原生插件。
abstract class WebpClipboardWriter {
  Future<void> write(Uint8List bytes, {required String fileName});
}

class SystemWebpClipboardWriter implements WebpClipboardWriter {
  const SystemWebpClipboardWriter();

  @override
  Future<void> write(Uint8List bytes, {required String fileName}) async {
    final clipboard = sc.SystemClipboard.instance;
    if (clipboard == null) {
      throw const PixivException('当前平台不支持写入图片剪贴板，请改用保存文件。');
    }
    final html =
        '<img src="data:image/webp;base64,${base64Encode(bytes)}" '
        'alt="${_escapeHtml(fileName)}">';
    final item = sc.DataWriterItem(suggestedName: fileName);
    // 支持 image/webp 的应用会读取第一项；富文本应用可使用 HTML 回退。
    item.add(sc.Formats.webp(bytes));
    item.add(sc.Formats.htmlText(html));
    var hasVirtualFile = false;
    if (item.virtualFileSupported) {
      try {
        // Windows 与 iOS 上提供由内存支撑的虚拟 .webp 文件：聊天软件可以直接
        // 把它当作附件粘贴，系统不会创建临时文件。
        item.addVirtualFile(
          format: sc.Formats.webp,
          storageSuggestion: sc.VirtualFileStorage.memory,
          provider: (sinkProvider, progress) {
            final sink = sinkProvider(fileSize: bytes.length);
            sink.add(bytes);
            sink.close();
            progress.updateProgress(1);
          },
        );
        hasVirtualFile = true;
      } catch (_) {
        hasVirtualFile = false;
      }
    }
    try {
      await clipboard.write([item]);
    } catch (_) {
      if (!hasVirtualFile) rethrow;
      // 某些剪贴板接收端不接受数据格式与虚拟文件并存，退回纯 image/webp。
      try {
        final fallback = sc.DataWriterItem(suggestedName: fileName)
          ..add(sc.Formats.webp(bytes));
        await clipboard.write([fallback]);
      } catch (error) {
        throw PixivException('写入剪贴板失败：$error');
      }
    }
  }
}

String _escapeHtml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('"', '&quot;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

/// 动图导出服务。所有结果只保存在内存里，只有用户主动保存时才写入文件。
class UgoiraExporter {
  UgoiraExporter({WebpClipboardWriter? clipboard})
    : clipboard = clipboard ?? const SystemWebpClipboardWriter();

  final WebpClipboardWriter clipboard;
  final Map<String, Uint8List> _webpCache = {};
  final Map<String, Uint8List> _gifCache = {};

  Future<Uint8List> encodeWebp(
    UgoiraPackage package, {
    int quality = 82,
  }) async {
    final key = '${package.artworkId}:$quality';
    final cached = _webpCache[key];
    if (cached != null) return cached;
    final request = UgoiraEncodeRequest(
      frames: package.frames
          .map((frame) => frame.bytes)
          .toList(growable: false),
      delaysMs: package.frames
          .map((frame) => frame.delayMs)
          .toList(growable: false),
      format: UgoiraOutputFormat.webp,
      quality: quality,
    );
    final bytes = await compute(encodeUgoiraAnimation, request);
    _webpCache[key] = bytes;
    return bytes;
  }

  Future<Uint8List> encodeGif(UgoiraPackage package) async {
    final cached = _gifCache[package.artworkId];
    if (cached != null) return cached;
    final request = UgoiraEncodeRequest(
      frames: package.frames
          .map((frame) => frame.bytes)
          .toList(growable: false),
      delaysMs: package.frames
          .map((frame) => frame.delayMs)
          .toList(growable: false),
      format: UgoiraOutputFormat.gif,
    );
    final bytes = await compute(encodeUgoiraAnimation, request);
    _gifCache[package.artworkId] = bytes;
    return bytes;
  }

  Future<void> copyWebp(Uint8List bytes, {required String fileName}) =>
      clipboard.write(bytes, fileName: fileName);

  void clearCache(String artworkId) {
    _webpCache.removeWhere((key, _) => key.startsWith('$artworkId:'));
    _gifCache.remove(artworkId);
  }
}
