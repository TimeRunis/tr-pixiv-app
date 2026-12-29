import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tr_pixiv/core/services/credential_store.dart';
import 'package:tr_pixiv/data/models.dart';
import 'package:tr_pixiv/data/ugoira_codec.dart';
import 'package:tr_pixiv/data/ugoira_exporter.dart';

Uint8List _pngFrame(int red, int green, int blue) {
  final image = img.Image(width: 12, height: 8);
  img.fill(image, color: img.ColorRgb8(red, green, blue));
  return Uint8List.fromList(img.encodePng(image));
}

Uint8List _zipFrames(List<Uint8List> frames) {
  final archive = Archive();
  for (var i = 0; i < frames.length; i++) {
    archive.addFile(
      ArchiveFile.bytes('${i.toString().padLeft(6, '0')}.png', frames[i]),
    );
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

int _countAscii(Uint8List bytes, String needle) {
  final pattern = needle.codeUnits;
  var count = 0;
  for (var i = 0; i <= bytes.length - pattern.length; i++) {
    var match = true;
    for (var j = 0; j < pattern.length; j++) {
      if (bytes[i + j] != pattern[j]) {
        match = false;
        break;
      }
    }
    if (match) count++;
  }
  return count;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final red = _pngFrame(230, 30, 40);
  final blue = _pngFrame(30, 80, 230);
  final zipBytes = _zipFrames([red, blue]);
  const frameSpecs = [
    UgoiraFrameInfo(file: '000000.png', delayMs: 120),
    UgoiraFrameInfo(file: '000001.png', delayMs: 80),
  ];

  UgoiraPackage decodeSample() => decodeUgoiraArchive(
    UgoiraArchiveRequest(
      artworkId: '1001',
      zipBytes: zipBytes,
      frames: frameSpecs,
    ),
  );

  group('Ugoira 解包', () {
    test('按元数据顺序取出帧与时长', () {
      final package = decodeSample();
      expect(package.frameCount, 2);
      expect(package.width, 12);
      expect(package.height, 8);
      expect(package.totalDurationMs, 200);
      expect(package.frames.first.bytes, red);
      expect(package.frames.last.bytes, blue);
      expect(package.frames.first.delayMs, 120);
    });

    test('缺少帧、空包或损坏数据会被拒绝', () {
      expect(
        () => decodeUgoiraArchive(
          UgoiraArchiveRequest(
            artworkId: '1',
            zipBytes: zipBytes,
            frames: const [UgoiraFrameInfo(file: 'missing.png', delayMs: 100)],
          ),
        ),
        throwsA(isA<UgoiraFormatException>()),
      );
      expect(
        () => decodeUgoiraArchive(
          UgoiraArchiveRequest(
            artworkId: '1',
            zipBytes: Uint8List(0),
            frames: const [],
          ),
        ),
        throwsA(isA<UgoiraFormatException>()),
      );
      expect(
        () => decodeUgoiraArchive(
          UgoiraArchiveRequest(
            artworkId: '1',
            zipBytes: Uint8List.fromList([1, 2, 3, 4]),
            frames: frameSpecs,
          ),
        ),
        throwsA(isA<UgoiraFormatException>()),
      );
    });
  });

  group('Ugoira 流式解码', () {
    test('逐字节喂入时，在 zip 尚未下载完就产出可播放的帧', () {
      final decoder = UgoiraStreamDecoder(
        artworkId: '1001',
        frames: frameSpecs,
      );
      var firstReadyAt = -1;
      for (var i = 0; i < zipBytes.length; i++) {
        decoder.addChunk([zipBytes[i]]);
        if (firstReadyAt < 0 && decoder.loadedFrameCount > 0) {
          firstReadyAt = i + 1;
        }
      }
      expect(firstReadyAt, greaterThan(0));
      expect(firstReadyAt, lessThan(zipBytes.length));
      expect(decoder.loadedFrameCount, 2);
      expect(decoder.isComplete, isTrue);
      expect(decoder.needsFallback, isFalse);
      final package = decoder.toPackage();
      expect(package.frameCount, 2);
      expect(package.width, 12);
      expect(package.height, 8);
      expect(package.frames.first.bytes, red);
      expect(package.frames.last.bytes, blue);
      expect(package.frames.first.delayMs, 120);
      expect(package.frames.last.delayMs, 80);
    });
  });

  group('动图编码', () {
    test('WebP 是带所有 ANMF 帧的动态 WebP', () {
      final bytes = encodeUgoiraAnimation(
        UgoiraEncodeRequest(
          frames: [red, blue],
          delaysMs: const [120, 80],
          format: UgoiraOutputFormat.webp,
          quality: 85,
        ),
      );
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WEBP');
      expect(_countAscii(bytes, 'VP8X'), 1);
      expect(_countAscii(bytes, 'ANIM'), 1);
      expect(_countAscii(bytes, 'ANMF'), 2);
      final decoded = img.decodeImage(bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 12);
      expect(decoded.height, 8);
      expect(decoded.numFrames, 2);
    });

    test('GIF 可以解码并保留两帧', () {
      final bytes = encodeUgoiraAnimation(
        UgoiraEncodeRequest(
          frames: [red, blue],
          delaysMs: const [120, 80],
          format: UgoiraOutputFormat.gif,
        ),
      );
      expect(String.fromCharCodes(bytes.sublist(0, 6)), 'GIF89a');
      final decoded = img.decodeImage(bytes);
      expect(decoded, isNotNull);
      expect(decoded!.numFrames, 2);
      expect(decoded.frames.map((frame) => frame.frameDuration), [120, 80]);
    });

    for (final format in UgoiraOutputFormat.values) {
      test('${format.name} 缩放并转换帧率后保留总时长', () {
        for (final fps in [15, 24, 30]) {
          final bytes = encodeUgoiraAnimation(
            UgoiraEncodeRequest(
              frames: [red, blue],
              delaysMs: const [600, 400],
              format: format,
              scale: 0.5,
              frameRate: fps,
            ),
          );
          final decoded = img.decodeImage(bytes)!;
          expect((decoded.width, decoded.height), (6, 4));
          expect(decoded.numFrames, fps);
          final totalMs = decoded.frames.fold<int>(
            0,
            (sum, frame) => sum + frame.frameDuration,
          );
          expect(totalMs, 1000);
        }
      });
    }

    test('帧数与时长不匹配会被拒绝', () {
      expect(
        () => encodeUgoiraAnimation(
          UgoiraEncodeRequest(
            frames: [red],
            delaysMs: const [100, 100],
            format: UgoiraOutputFormat.webp,
          ),
        ),
        throwsA(isA<UgoiraFormatException>()),
      );
    });
  });

  test('导出服务缓存 WebP 并通过剪贴板写入内存字节', () async {
    final clipboard = _FakeClipboard();
    final exporter = UgoiraExporter(clipboard: clipboard);
    final package = decodeSample();
    final first = await exporter.encodeWebp(package);
    final second = await exporter.encodeWebp(package);
    expect(identical(first, second), isTrue);
    await exporter.copyWebp(first, fileName: '星海_1001.webp');
    expect(clipboard.bytes, first);
    expect(clipboard.fileName, '星海_1001.webp');
    final gif = await exporter.encodeGif(package);
    expect(String.fromCharCodes(gif.sublist(0, 6)), 'GIF89a');
    expect(identical(await exporter.encodeGif(package), gif), isTrue);
  });

  test('GIF 按缩放和帧率分别缓存，清理后重新编码', () async {
    final exporter = UgoiraExporter();
    final package = decodeSample();
    Future<Uint8List> smallGif() =>
        exporter.encodeGif(package, scale: 0.5, frameRate: 30);
    final small = await smallGif();
    expect(await smallGif(), same(small));
    final originalRate = await exporter.encodeGif(package, scale: 0.5);
    final larger = await exporter.encodeGif(
      package,
      scale: 0.75,
      frameRate: 30,
    );
    expect(img.decodeImage(small)!.numFrames, 6);
    expect(img.decodeImage(originalRate)!.numFrames, 2);
    expect(img.decodeImage(larger)!.width, 9);
    exporter.clearCache(package.artworkId);
    expect(await smallGif(), isNot(same(small)));
  });

  test('Session ID 规范化', () {
    expect(normalizeSessionId('12345678_abcdef'), '12345678_abcdef');
    expect(
      normalizeSessionId('PHPSESSID=12345678_abcdef; path=/'),
      '12345678_abcdef',
    );
    expect(normalizeSessionId('abc'), isNull);
    expect(normalizeSessionId('bad session value with spaces'), isNull);
    expect(normalizeSessionId(''), isNull);
  });
}

class _FakeClipboard implements WebpClipboardWriter {
  Uint8List? bytes;
  String? fileName;

  @override
  Future<void> write(Uint8List bytes, {required String fileName}) async {
    this.bytes = bytes;
    this.fileName = fileName;
  }
}
