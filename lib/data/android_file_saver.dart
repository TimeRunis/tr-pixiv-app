import 'dart:io' show Platform;

import 'package:flutter/services.dart';

const _androidFileSaverChannel = MethodChannel('app.trpixiv/file_saver');

/// Opens Android's system file creator and writes the bytes to the selected URI.
///
/// Android's `file_selector` implementation supports opening files and folders,
/// but it does not implement `getSaveLocation`. Keep this platform detail here
/// so image and animation exports use the same save flow.
Future<String?> saveBytesOnAndroid(
  Uint8List bytes, {
  required String fileName,
  required String mimeType,
}) async {
  if (!Platform.isAndroid) {
    throw UnsupportedError('Android 文件保存通道只能在 Android 上使用。');
  }
  final result = await _androidFileSaverChannel.invokeMethod<Object?>(
    'saveFile',
    <String, Object?>{
      'bytes': bytes,
      'fileName': fileName,
      'mimeType': mimeType,
    },
  );
  return result is String && result.isNotEmpty ? result : null;
}
