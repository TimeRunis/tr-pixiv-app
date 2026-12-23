import 'dart:io';

import 'package:path/path.dart' as p;

/// Starts the small native updater that replaces a Windows portable bundle
/// after this Flutter process exits.
class WindowsUpdate {
  const WindowsUpdate._();

  static Future<void> apply(String extractedPath) async {
    if (!Platform.isWindows) {
      throw UnsupportedError('Windows updater is only available on Windows.');
    }
    final stage = Directory(extractedPath);
    if (!stage.isAbsolute || !stage.existsSync()) {
      throw const FileSystemException('Windows 更新目录不存在。');
    }
    final root = File(Platform.resolvedExecutable).parent;
    final source = File(p.join(root.path, 'data', 'tr_pixiv_update.exe'));
    if (!source.existsSync()) {
      throw const FileSystemException('当前版本缺少 Windows 更新程序。');
    }
    final helper = File(
      p.join(stage.parent.path, 'tr_pixiv_update-${pid.toString()}.exe'),
    );
    await source.copy(helper.path);
    try {
      await Process.start(
        helper.path,
        [pid.toString(), root.path, stage.path, helper.path],
        workingDirectory: root.path,
        mode: ProcessStartMode.detached,
      );
    } catch (_) {
      try {
        await helper.delete();
      } catch (_) {}
      rethrow;
    }
    // The updater waits for this process before touching locked DLLs.
    exit(0);
  }
}
