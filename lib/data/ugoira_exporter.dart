import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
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

  Future<Uint8List> encodeMp4(
    UgoiraPackage package, {
    double scale = 1,
    int? frameRate,
  }) async {
    final key = (
      artworkId: package.artworkId,
      format: UgoiraOutputFormat.mp4,
      scale: scale,
      frameRate: frameRate,
      quality: 0,
    );
    final cached = _cache[key];
    if (cached != null) return cached;

    final root = await getTemporaryDirectory();
    final work = await Directory(
      p.join(
        root.path,
        'tr-pixiv-mp4-${package.artworkId}-${DateTime.now().microsecondsSinceEpoch}',
      ),
    ).create(recursive: true);
    final output = File(p.join(work.path, 'output.mp4'));
    try {
      final list = StringBuffer('ffconcat version 1.0\n');
      for (var index = 0; index < package.frames.length; index++) {
        final path = p.join(
          work.path,
          'frame-${index.toString().padLeft(4, '0')}.jpg',
        );
        await File(path).writeAsBytes(package.frames[index].bytes, flush: true);
        final escaped = path.replaceAll('\\', '/').replaceAll("'", "'\\''");
        list
          ..writeln("file '$escaped'")
          ..writeln('duration ${package.frames[index].delayMs / 1000}');
      }
      // concat 要求最后一帧再次出现，才能保留最后一帧的时长。
      final last = p
          .join(
            work.path,
            'frame-${(package.frames.length - 1).toString().padLeft(4, '0')}.jpg',
          )
          .replaceAll('\\', '/')
          .replaceAll("'", "'\\''");
      list.writeln("file '$last'");
      final listPath = p.join(work.path, 'frames.txt');
      await File(listPath).writeAsString(list.toString(), flush: true);

      final factor = scale.clamp(0.25, 1.0).toStringAsFixed(4);
      final videoFilter =
          'scale=trunc(iw*$factor/2)*2:trunc(ih*$factor/2)*2:flags=lanczos'
          '${frameRate == null ? '' : ',fps=${frameRate.clamp(1, 60)}'}';
      final command = [
        '-hide_banner',
        '-loglevel',
        'error',
        '-y',
        '-f',
        'concat',
        '-safe',
        '0',
        '-i',
        listPath,
        '-vf',
        videoFilter,
        if (frameRate == null) ...['-fps_mode', 'vfr'],
        '-an',
        '-c:v',
        'mpeg4',
        '-q:v',
        '4',
        '-pix_fmt',
        'yuv420p',
        '-movflags',
        '+faststart',
        output.path,
      ];
      final session = await FFmpegKit.executeWithArguments(command);
      final returnCode = await session.getReturnCode();
      if (!ReturnCode.isSuccess(returnCode) ||
          !await output.exists() ||
          await output.length() == 0) {
        final logs = (await session.getOutput() ?? '').trim();
        throw UgoiraFormatException(
          logs.isEmpty ? 'MP4 编码失败。' : 'MP4 编码失败：$logs',
        );
      }
      final bytes = await output.readAsBytes();
      _cache[key] = bytes;
      return bytes;
    } finally {
      try {
        await work.delete(recursive: true);
      } catch (_) {}
    }
  }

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

  Future<void> copyBytes(Uint8List bytes, {required String fileName}) async {
    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux) {
      final file = await ClipboardTempFiles.write(bytes, fileName);
      try {
        final copied = await Pasteboard.writeFiles([file.path]);
        if (!copied) throw const PixivException('写入剪贴板失败，请改用保存文件。');
      } catch (error) {
        if (error is PixivException) rethrow;
        throw PixivException('写入剪贴板失败：$error');
      }
      return;
    }
    throw const PixivException('当前平台不支持复制文件，请改用转发或保存。');
  }

  /// 将生成的 WebP、GIF 或 MP4 交给系统转发面板。
  ///
  /// 这里和桌面剪贴板复制分开，确保所有输出格式都能通过系统文件转发，
  /// Android、iOS 和 Windows 使用同一条调用路径。
  Future<void> shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mimeType,
  }) async {
    try {
      await share_plus.SharePlus.instance.share(
        share_plus.ShareParams(
          title: fileName,
          files: [
            share_plus.XFile.fromData(
              bytes,
              mimeType: mimeType,
              name: fileName,
            ),
          ],
          fileNameOverrides: [fileName],
        ),
      );
    } catch (error) {
      throw PixivException('打开系统转发面板失败：$error');
    }
  }

  void clearCache(String artworkId) {
    _cache.removeWhere((key, _) => key.artworkId == artworkId);
  }
}
