import 'package:flutter/foundation.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:share_plus/share_plus.dart' as share_plus;

import 'clipboard_temp_files.dart';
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
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await share_plus.SharePlus.instance.share(
          share_plus.ShareParams(
            title: fileName,
            files: [
              share_plus.XFile.fromData(
                bytes,
                mimeType: 'image/webp',
                name: fileName,
              ),
            ],
            fileNameOverrides: [fileName],
          ),
        );
      } catch (error) {
        throw PixivException('打开系统转发面板失败：$error');
      }
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux) {
      final file = await ClipboardTempFiles.write(bytes, fileName);
      try {
        final copied = await Pasteboard.writeFiles([file.path]);
        if (!copied) {
          throw const PixivException('写入剪贴板失败，请改用保存文件。');
        }
      } catch (error) {
        if (error is PixivException) rethrow;
        throw PixivException('写入剪贴板失败：$error');
      }
      return;
    }

    throw const PixivException('当前平台不支持转发动态 WebP，请改用保存文件。');
  }
}

/// 动图导出服务。所有结果只保存在内存里，只有用户主动保存时才写入文件。
class UgoiraExporter {
  UgoiraExporter({WebpClipboardWriter? clipboard})
    : clipboard = clipboard ?? const SystemWebpClipboardWriter();

  final WebpClipboardWriter clipboard;
  final Map<String, Uint8List> _webpCache = {};
  final Map<String, Uint8List> _gifCache = {};

  Future<Uint8List> encodeWebp(UgoiraPackage package, {int quality = 82}) =>
      encodeWebpWithSettings(package, quality: quality);

  Future<Uint8List> encodeWebpWithSettings(
    UgoiraPackage package, {
    int quality = 82,
    double scale = 1,
    int? frameRate,
  }) async {
    final scaleKey = scale.toStringAsFixed(2);
    final key =
        '${package.artworkId}:$quality:$scaleKey:${frameRate ?? 'source'}';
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
      scale: scale,
      frameRate: frameRate,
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
