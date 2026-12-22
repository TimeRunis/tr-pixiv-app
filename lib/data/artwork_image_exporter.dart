import 'dart:io' show Platform;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:share_plus/share_plus.dart' as share_plus;

import 'android_file_saver.dart';
import 'pixiv_client.dart' show PixivException;

/// 把静态图片写入系统剪贴板。抽出接口便于测试保存 / 复制链路。
abstract class ImageClipboardWriter {
  Future<void> write(Uint8List bytes, {required String fileName});
}

class SystemImageClipboardWriter implements ImageClipboardWriter {
  const SystemImageClipboardWriter();

  @override
  Future<void> write(Uint8List bytes, {required String fileName}) async {
    if (!_isPng(bytes) && !_isJpeg(bytes)) {
      throw const PixivException('这张图片不是 PNG / JPEG 格式，无法复制到剪贴板，请改用保存文件。');
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      await share_plus.SharePlus.instance.share(
        share_plus.ShareParams(
          title: fileName,
          files: [
            share_plus.XFile.fromData(
              bytes,
              mimeType: _mimeTypeForExtension(imageExtensionFromUrl(fileName)),
              name: fileName,
            ),
          ],
          fileNameOverrides: [fileName],
        ),
      );
      return;
    }

    try {
      await Pasteboard.writeImage(bytes);
    } catch (error) {
      throw PixivException('写入剪贴板失败：$error');
    }
  }
}

bool _isPng(Uint8List bytes) {
  const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (bytes.length < signature.length) return false;
  for (var i = 0; i < signature.length; i++) {
    if (bytes[i] != signature[i]) return false;
  }
  return true;
}

bool _isJpeg(Uint8List bytes) =>
    bytes.length >= 3 &&
    bytes[0] == 0xFF &&
    bytes[1] == 0xD8 &&
    bytes[2] == 0xFF;

typedef ImageSavePicker = Future<String?> Function({
  required String fileName,
  required String mimeType,
  required String extension,
});

/// 普通静态图片的保存 / 复制服务。与动图导出不同，它直接保存当前显示的
/// 原始图片字节，不重新编码。
class ArtworkImageExporter {
  ArtworkImageExporter({
    ImageClipboardWriter? clipboard,
    ImageSavePicker? savePicker,
  }) : clipboard = clipboard ?? const SystemImageClipboardWriter(),
       savePicker = savePicker ?? _pickSaveLocation,
       _useAndroidFileSaver = savePicker == null;

  final ImageClipboardWriter clipboard;
  final ImageSavePicker savePicker;
  final bool _useAndroidFileSaver;

  Future<void> copy(Uint8List bytes, {required String fileName}) =>
      clipboard.write(bytes, fileName: fileName);

  Future<share_plus.ShareResult> share(
    Uint8List bytes, {
    required String fileName,
    required String text,
  }) => share_plus.SharePlus.instance.share(
    share_plus.ShareParams(
      title: fileName,
      text: text,
      files: [
        share_plus.XFile.fromData(
          bytes,
          mimeType: _mimeTypeForExtension(imageExtensionFromUrl(fileName)),
          name: fileName,
        ),
      ],
      fileNameOverrides: [fileName],
    ),
  );

  Future<String?> save(
    Uint8List bytes, {
    required String fileName,
    required String extension,
  }) async {
    final normalized = extension.toLowerCase() == 'jpeg'
        ? 'jpg'
        : extension.toLowerCase();
    final mimeType = _mimeTypeForExtension(normalized);
    if (Platform.isAndroid && _useAndroidFileSaver) {
      return saveBytesOnAndroid(bytes, fileName: fileName, mimeType: mimeType);
    }
    final path = await savePicker(
      fileName: fileName,
      mimeType: mimeType,
      extension: normalized,
    );
    if (path == null) return null;
    final file = XFile.fromData(bytes, mimeType: mimeType, name: fileName);
    await file.saveTo(path);
    return path;
  }

  static Future<String?> _pickSaveLocation({
    required String fileName,
    required String mimeType,
    required String extension,
  }) async {
    final location = await getSaveLocation(
      suggestedName: fileName,
      acceptedTypeGroups: [
        XTypeGroup(
          label: switch (extension) {
            'png' => 'PNG 图片',
            'gif' => 'GIF 图片',
            'webp' => 'WebP 图片',
            _ => 'JPEG 图片',
          },
          extensions: [extension],
          mimeTypes: [mimeType],
        ),
      ],
      confirmButtonText: '保存',
    );
    return location?.path;
  }
}

String _mimeTypeForExtension(String extension) =>
    switch (extension.toLowerCase() == 'jpeg'
    ? 'jpg'
    : extension.toLowerCase()) {
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };

/// 从 pixiv 图片 URL 推断保存扩展名；无法识别时回退为 jpg。
String imageExtensionFromUrl(String url) {
  final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
  final name = segments.isEmpty ? '' : segments.last;
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) return 'jpg';
  final extension = name.substring(dot + 1).toLowerCase();
  if (extension == 'jpeg') return 'jpg';
  if (extension == 'png' ||
      extension == 'jpg' ||
      extension == 'gif' ||
      extension == 'webp') {
    return extension;
  }
  return 'jpg';
}
