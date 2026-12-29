import 'dart:io';

import 'package:url_launcher/url_launcher.dart';

/// 在系统文件管理器中打开目录（可同时选中一个文件）。
///
/// Windows / macOS / Linux 使用系统自带命令；其他平台回退到 url_launcher。
Future<bool> openLocalDirectory(String path, {String? selectFile}) async {
  try {
    if (Platform.isWindows) {
      final args = selectFile == null ? [path] : ['/select,', selectFile];
      await Process.start(
        'explorer.exe',
        args,
        mode: ProcessStartMode.detached,
      );
      return true;
    }
    if (Platform.isMacOS) {
      final args = selectFile == null ? [path] : ['-R', selectFile];
      await Process.start('open', args, mode: ProcessStartMode.detached);
      return true;
    }
    if (Platform.isLinux) {
      await Process.start('xdg-open', [
        selectFile ?? path,
      ], mode: ProcessStartMode.detached);
      return true;
    }
    return await launchUrl(
      Uri.directory(path),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    return false;
  }
}
