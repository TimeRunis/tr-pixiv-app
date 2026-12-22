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

typedef _ExportKey = ({
  String artworkId,
  UgoiraOutputFormat format,
  double scale,
  int? frameRate,
  int quality,
});

/// 按作品和输出参数缓存编码结果。
class UgoiraExporter {
  UgoiraExporter({WebpClipboardWriter? clipboard})
    : clipboard = clipboard ?? const SystemWebpClipboardWriter();

  final WebpClipboardWriter clipboard;
  final Map<_ExportKey, Uint8List> _cache = {};

  Future<Uint8List> encodeWebp(UgoiraPackage package, {int quality = 82}) =>
      encodeWebpWithSettings(package, quality: quality);

  Future<Uint8List> encodeWebpWithSettings(
    UgoiraPackage package, {
    int quality = 82,
    double scale = 1,
    int? frameRate,
  }) => _encode(
    package,
    UgoiraOutputFormat.webp,
    quality: quality,
    scale: scale,
    frameRate: frameRate,
  );

  Future<Uint8List> encodeGif(
    UgoiraPackage package, {
    double scale = 1,
    int? frameRate,
  }) => _encode(
    package,
    UgoiraOutputFormat.gif,
    scale: scale,
    frameRate: frameRate,
  );

  Future<Uint8List> _encode(
    UgoiraPackage package,
    UgoiraOutputFormat format, {
    int quality = 82,
    required double scale,
    required int? frameRate,
  }) async {
    final key = (
      artworkId: package.artworkId,
      format: format,
      scale: scale,
      frameRate: frameRate,
      quality: quality,
    );
    final cached = _cache[key];
    if (cached != null) return cached;
    final request = UgoiraEncodeRequest(
      frames: package.frames
          .map((frame) => frame.bytes)
          .toList(growable: false),
      delaysMs: package.frames
          .map((frame) => frame.delayMs)
          .toList(growable: false),
      format: format,
      quality: quality,
      scale: scale,
      frameRate: frameRate,
    );
    final bytes = await compute(encodeUgoiraAnimation, request);
    _cache[key] = bytes;
    return bytes;
  }

  Future<void> copyWebp(Uint8List bytes, {required String fileName}) =>
      clipboard.write(bytes, fileName: fileName);

  void clearCache(String artworkId) {
    _cache.removeWhere((key, _) => key.artworkId == artworkId);
  }
}
