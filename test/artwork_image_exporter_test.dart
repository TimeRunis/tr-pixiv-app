import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tr_pixiv/data/artwork_image_exporter.dart';

class _FakeClipboardWriter implements ImageClipboardWriter {
  Uint8List? bytes;
  String? fileName;

  @override
  Future<void> write(Uint8List bytes, {required String fileName}) async {
    this.bytes = bytes;
    this.fileName = fileName;
  }
}

void main() {
  test('静态图片保存写入原始字节，复制交给剪贴板 writer', () async {
    final directory = await Directory.systemTemp.createTemp('tr_static_image_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final target = File('${directory.path}/star.png');
    final writer = _FakeClipboardWriter();
    String? pickedFileName;
    String? pickedMime;
    String? pickedExtension;
    final exporter = ArtworkImageExporter(
      clipboard: writer,
      savePicker:
          ({
            required String fileName,
            required String mimeType,
            required String extension,
          }) async {
            pickedFileName = fileName;
            pickedMime = mimeType;
            pickedExtension = extension;
            return target.path;
          },
    );
    final bytes = Uint8List.fromList([137, 80, 78, 71, 1, 2, 3, 4]);
    await exporter.copy(bytes, fileName: '星海_p1.png');
    expect(writer.bytes, bytes);
    expect(writer.fileName, '星海_p1.png');

    final saved = await exporter.save(
      bytes,
      fileName: '星海_p1.png',
      extension: 'png',
    );
    expect(saved, target.path);
    expect(pickedFileName, '星海_p1.png');
    expect(pickedMime, 'image/png');
    expect(pickedExtension, 'png');
    expect(await target.readAsBytes(), bytes);

    await exporter.save(bytes, fileName: 'page.jpeg', extension: 'jpeg');
    expect(pickedExtension, 'jpg');
    expect(pickedMime, 'image/jpeg');

    final canceled = ArtworkImageExporter(
      clipboard: writer,
      savePicker: ({
        required String fileName,
        required String mimeType,
        required String extension,
      }) async => null,
    );
    expect(
      await canceled.save(bytes, fileName: 'x.png', extension: 'png'),
      isNull,
    );
  });

  test('从 pixiv 图片 URL 取保存扩展名', () {
    expect(
      imageExtensionFromUrl('https://i.pximg.net/img-original/a_1001_p0.PNG'),
      'png',
    );
    expect(
      imageExtensionFromUrl('https://i.pximg.net/img-master/a_1001_p0.jpeg'),
      'jpg',
    );
    expect(
      imageExtensionFromUrl('https://i.pximg.net/img-master/a_1001_p0.jpg?x=1'),
      'jpg',
    );
    expect(imageExtensionFromUrl('https://i.pximg.net/no-extension'), 'jpg');
  });
}
