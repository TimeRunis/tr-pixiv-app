import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ClipboardTempFiles {
  ClipboardTempFiles._();

  static const _directoryName = 'tr_pixiv_clipboard';

  static Future<Directory> _directory() async {
    final temporaryDirectory = await getTemporaryDirectory();
    return Directory(p.join(temporaryDirectory.path, _directoryName));
  }

  static Future<void> clearOnStartup() async {
    final directory = await _directory();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }

  static Future<File> write(Uint8List bytes, String fileName) async {
    final directory = await _directory();
    await directory.create(recursive: true);
    final safeName = p.basename(fileName).replaceAll(RegExp(r'[^\w.-]'), '_');
    final file = File(
      p.join(
        directory.path,
        '${DateTime.now().microsecondsSinceEpoch}_$safeName',
      ),
    );
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
