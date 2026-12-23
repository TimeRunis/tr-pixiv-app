import 'dart:convert';
import 'dart:io' as io;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;

import 'models.dart';

class UgoiraFormatException implements Exception {
  const UgoiraFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UgoiraFrame {
  const UgoiraFrame({required this.bytes, required this.delayMs});

  final Uint8List bytes;
  final int delayMs;
}

class UgoiraPackage {
  UgoiraPackage({
    required this.artworkId,
    required List<UgoiraFrame> frames,
    required this.width,
    required this.height,
  }) : frames = List.unmodifiable(frames);

  final String artworkId;
  final List<UgoiraFrame> frames;
  final int width;
  final int height;

  int get frameCount => frames.length;
  int get totalDurationMs =>
      frames.fold(0, (total, frame) => total + frame.delayMs);

  /// 根据原始帧时长计算平均帧率，供导出设置展示。
  double get originalFrameRate =>
      totalDurationMs <= 0 ? 0 : frameCount * 1000 / totalDurationMs;
}

/// [compute] 只接受一个参数，因此把解包所需的数据打包在一起。
class UgoiraArchiveRequest {
  const UgoiraArchiveRequest({
    required this.artworkId,
    required this.zipBytes,
    required this.frames,
  });

  final String artworkId;
  final Uint8List zipBytes;
  final List<UgoiraFrameInfo> frames;
}

enum UgoiraOutputFormat { gif, webp, mp4 }

class UgoiraEncodeRequest {
  const UgoiraEncodeRequest({
    required this.frames,
    required this.delaysMs,
    required this.format,
    this.quality = 82,
    this.lossless = false,
    this.scale = 1,
    this.frameRate,
  });

  final List<Uint8List> frames;
  final List<int> delaysMs;
  final UgoiraOutputFormat format;
  final int quality;
  final bool lossless;
  final double scale;
  final int? frameRate;
}

/// 在后台 isolate 中解压 pixiv 的 ugoira ZIP，并校验所有帧。
UgoiraPackage decodeUgoiraArchive(UgoiraArchiveRequest request) {
  if (request.zipBytes.isEmpty) {
    throw const UgoiraFormatException('动图压缩包是空的。');
  }
  if (request.frames.isEmpty) {
    throw const UgoiraFormatException('动图没有帧信息。');
  }
  if (request.frames.length > 600) {
    throw const UgoiraFormatException('动图帧数超过 600，已停止处理。');
  }

  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(request.zipBytes, verify: true);
  } catch (_) {
    throw const UgoiraFormatException('动图压缩包损坏或格式不受支持。');
  }

  var totalBytes = 0;
  final entries = <String, ArchiveFile>{};
  for (final file in archive) {
    if (!file.isFile) continue;
    totalBytes += file.size;
    if (totalBytes > 384 * 1024 * 1024) {
      throw const UgoiraFormatException('动图解压后的体积过大，已停止处理。');
    }
    entries[file.name] = file;
    entries.putIfAbsent(file.name.split('/').last, () => file);
  }

  final frames = <UgoiraFrame>[];
  var canvasWidth = 0;
  var canvasHeight = 0;
  for (final info in request.frames) {
    final entry = entries[info.file] ?? entries[info.file.split('/').last];
    if (entry == null) {
      throw UgoiraFormatException('动图包缺少帧文件：${info.file}');
    }
    final bytes = entry.readBytes();
    if (bytes == null || bytes.isEmpty) {
      throw UgoiraFormatException('动图帧无法读取：${info.file}');
    }
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw UgoiraFormatException('无法解码动图帧：${info.file}');
    }
    if (canvasWidth == 0) {
      canvasWidth = decoded.width;
      canvasHeight = decoded.height;
      if (canvasWidth <= 0 ||
          canvasHeight <= 0 ||
          canvasWidth > 8192 ||
          canvasHeight > 8192) {
        throw const UgoiraFormatException('动图尺寸异常，已停止处理。');
      }
    } else if (decoded.width != canvasWidth || decoded.height != canvasHeight) {
      throw const UgoiraFormatException('动图各帧的尺寸不一致，无法合成。');
    }
    frames.add(
      UgoiraFrame(bytes: bytes, delayMs: info.delayMs.clamp(10, 60000)),
    );
  }

  return UgoiraPackage(
    artworkId: request.artworkId,
    frames: frames,
    width: canvasWidth,
    height: canvasHeight,
  );
}

/// 边下载边解析 Ugoira 的 ZIP 本地文件记录。
///
/// pixiv 的 Ugoira 源本身就是一个 ZIP 帧包。这里不等待完整下载，而是在每个
/// 帧文件到齐后立刻按元数据顺序产出，让页面可以边加载边播放。遇到数据描述符
/// （bit 3）、ZIP64 或未知结构时 [needsFallback] 置位，由调用者在下载完成后
/// 回退到完整的 [decodeUgoiraArchive] 流程。
class UgoiraStreamDecoder {
  UgoiraStreamDecoder({
    required this.artworkId,
    required List<UgoiraFrameInfo> frames,
  }) : frameInfo = List.unmodifiable(frames) {
    if (frames.isEmpty) {
      throw const UgoiraFormatException('动图没有帧信息。');
    }
    if (frames.length > 600) {
      throw const UgoiraFormatException('动图帧数超过 600，已停止处理。');
    }
    for (var i = 0; i < frames.length; i++) {
      final name = frames[i].file.replaceAll('\\', '/');
      _indexByName.putIfAbsent(name, () => i);
      _indexByName.putIfAbsent(name.split('/').last, () => i);
    }
  }

  final String artworkId;
  final List<UgoiraFrameInfo> frameInfo;
  final Map<String, int> _indexByName = {};
  final Map<int, UgoiraFrame> _ready = {};
  final List<UgoiraFrame> _ordered = [];
  int _nextIndex = 0;
  int width = 0;
  int height = 0;
  bool _needsFallback = false;
  bool _finished = false;
  bool _pickedDimensions = false;

  Uint8List _buffer = Uint8List(64 * 1024);
  int _length = 0;
  _StreamZipEntry? _entry;

  bool get needsFallback => _needsFallback;
  int get loadedFrameCount => _ordered.length;
  int get frameCount => frameInfo.length;
  bool get isComplete => _ordered.length == frameInfo.length;
  List<UgoiraFrame> get frames => List.unmodifiable(_ordered);

  /// 把新到的下载字节送入解析器，返回本次刚就绪的连续帧。
  List<UgoiraFrame> addChunk(List<int> chunk) {
    if (_needsFallback || _finished || chunk.isEmpty) return const [];
    final before = _ordered.length;
    _append(chunk);
    _drain();
    if (_ordered.length == before) return const [];
    return List.unmodifiable(_ordered.sublist(before));
  }

  UgoiraPackage toPackage() {
    if (!isComplete) {
      throw const UgoiraFormatException('动图帧还没有全部加载完成。');
    }
    if (width <= 0 || height <= 0) {
      throw const UgoiraFormatException('动图尺寸无效，无法播放。');
    }
    return UgoiraPackage(
      artworkId: artworkId,
      frames: frames,
      width: width,
      height: height,
    );
  }

  void _append(List<int> chunk) {
    final needed = _length + chunk.length;
    if (needed > _buffer.length) {
      var capacity = _buffer.length;
      while (capacity < needed) {
        capacity *= 2;
      }
      final next = Uint8List(capacity)..setRange(0, _length, _buffer);
      _buffer = next;
    }
    _buffer.setRange(_length, needed, chunk);
    _length = needed;
  }

  void _consume(int count) {
    _length -= count;
    if (_length > 0) {
      _buffer.setRange(0, _length, _buffer, count);
    }
  }

  void _drain() {
    while (!_needsFallback && !_finished) {
      final entry = _entry;
      if (entry != null) {
        if (_length < entry.compressedSize) return;
        final index = _indexForName(entry.name);
        Uint8List? bytes;
        if (index != null) {
          final compressed = Uint8List.sublistView(
            _buffer,
            0,
            entry.compressedSize,
          );
          if (entry.method == 0) {
            bytes = Uint8List.fromList(compressed);
          } else {
            try {
              final decoded = io.ZLibDecoder(raw: true).convert(compressed);
              if (entry.uncompressedSize > 0 &&
                  decoded.length != entry.uncompressedSize) {
                throw const UgoiraFormatException('动图帧解压后的大小不正确。');
              }
              bytes = Uint8List.fromList(decoded);
            } on UgoiraFormatException {
              rethrow;
            } catch (_) {
              throw UgoiraFormatException('无法解压动图帧：${entry.name}');
            }
          }
        }
        _consume(entry.compressedSize);
        _entry = null;
        if (bytes != null) _acceptFrame(index!, entry.name, bytes);
        continue;
      }

      if (_length == 0) return;
      if (_length < 4) return;
      final header = ByteData.sublistView(_buffer, 0, _length);
      final signature = header.getUint32(0, Endian.little);
      if (signature == 0x02014b50 ||
          signature == 0x06054b50 ||
          signature == 0x06064b50) {
        _finished = true;
        return;
      }
      if (signature != 0x04034b50) {
        _needsFallback = true;
        return;
      }
      if (_length < 30) return;
      final flags = header.getUint16(6, Endian.little);
      final method = header.getUint16(8, Endian.little);
      final compressedSize = header.getUint32(18, Endian.little);
      final uncompressedSize = header.getUint32(22, Endian.little);
      final nameLength = header.getUint16(26, Endian.little);
      final extraLength = header.getUint16(28, Endian.little);
      // 数据描述符 / ZIP64 / 加密 / 非 store & deflate 的结构交给完整解码器。
      if ((flags & 0x08) != 0 ||
          (flags & 0x01) != 0 ||
          compressedSize == 0xffffffff ||
          uncompressedSize == 0xffffffff ||
          (method != 0 && method != 8)) {
        _needsFallback = true;
        return;
      }
      if (compressedSize > 128 * 1024 * 1024 ||
          uncompressedSize > 384 * 1024 * 1024) {
        _needsFallback = true;
        return;
      }
      final headerLength = 30 + nameLength + extraLength;
      if (_length < headerLength) return;
      final name = utf8
          .decode(
            Uint8List.sublistView(_buffer, 30, 30 + nameLength),
            allowMalformed: true,
          )
          .replaceAll('\\', '/');
      _consume(headerLength);
      _entry = _StreamZipEntry(
        name: name,
        method: method,
        compressedSize: compressedSize,
        uncompressedSize: uncompressedSize,
      );
    }
  }

  int? _indexForName(String name) {
    return _indexByName[name] ?? _indexByName[name.split('/').last];
  }

  void _acceptFrame(int index, String name, Uint8List bytes) {
    if (bytes.isEmpty) {
      throw UgoiraFormatException('动图帧无法读取：$name');
    }
    if (_ready.containsKey(index)) return;
    if (!_pickedDimensions) {
      _pickedDimensions = true;
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        throw UgoiraFormatException('无法解码动图帧：$name');
      }
      width = decoded.width;
      height = decoded.height;
      if (width <= 0 || height <= 0 || width > 8192 || height > 8192) {
        throw const UgoiraFormatException('动图尺寸异常，已停止处理。');
      }
    }
    _ready[index] = UgoiraFrame(
      bytes: bytes,
      delayMs: frameInfo[index].delayMs.clamp(10, 60000),
    );
    while (_ready.containsKey(_nextIndex)) {
      _ordered.add(_ready.remove(_nextIndex)!);
      _nextIndex++;
    }
  }
}

class _StreamZipEntry {
  const _StreamZipEntry({
    required this.name,
    required this.method,
    required this.compressedSize,
    required this.uncompressedSize,
  });

  final String name;
  final int method;
  final int compressedSize;
  final int uncompressedSize;
}

/// 把一组帧编码为循环播放的动图。运行在后台 isolate 中。
Uint8List encodeUgoiraAnimation(UgoiraEncodeRequest request) {
  if (request.frames.isEmpty) {
    throw const UgoiraFormatException('没有可编码的动图帧。');
  }
  if (request.frames.length != request.delaysMs.length) {
    throw const UgoiraFormatException('动图帧与帧时长的数量不一致。');
  }
  if (request.frames.length > 600) {
    throw const UgoiraFormatException('动图帧数超过 600，已停止处理。');
  }

  final decoded = <img.Image>[];
  for (var i = 0; i < request.frames.length; i++) {
    final image = img.decodeImage(request.frames[i]);
    if (image == null) {
      throw UgoiraFormatException('无法解码第 ${i + 1} 帧动图。');
    }
    final frame = img.Image.from(image, noAnimation: true);
    frame.frameDuration = request.delaysMs[i].clamp(10, 60000);
    if (decoded.isNotEmpty &&
        (frame.width != decoded.first.width ||
            frame.height != decoded.first.height)) {
      throw const UgoiraFormatException('动图各帧的尺寸不一致，无法合成。');
    }
    decoded.add(frame);
  }

  try {
    final frames = _prepareFrames(decoded, request);
    return switch (request.format) {
      UgoiraOutputFormat.webp => _encodeWebp(frames, request),
      UgoiraOutputFormat.gif => _encodeGif(frames),
      UgoiraOutputFormat.mp4 => throw const UgoiraFormatException(
        'MP4 需要使用视频编码器。',
      ),
    };
  } on UgoiraFormatException {
    rethrow;
  } catch (error) {
    throw UgoiraFormatException('动图编码失败：$error');
  }
}

Iterable<img.Image> _prepareFrames(
  List<img.Image> frames,
  UgoiraEncodeRequest request,
) {
  final scale = request.scale.clamp(0.25, 1.0);
  final width = math.max(1, (frames.first.width * scale).round());
  final height = math.max(1, (frames.first.height * scale).round());
  final scaledFrames = scale == 1
      ? frames
      : [
          for (final frame in frames)
            img.copyResize(
              frame,
              width: width,
              height: height,
              interpolation: img.Interpolation.linear,
            )..frameDuration = frame.frameDuration,
        ];
  return request.frameRate == null
      ? scaledFrames
      : _resampleFrames(scaledFrames, request.frameRate!);
}

Uint8List _encodeWebp(Iterable<img.Image> frames, UgoiraEncodeRequest request) {
  final iterator = frames.iterator..moveNext();
  final animation = iterator.current..loopCount = 0;
  while (iterator.moveNext()) {
    animation.addFrame(iterator.current);
  }
  final encoder = img.WebPEncoder(
    lossless: request.lossless,
    quality: request.quality.clamp(1, 100),
    method: 4,
  );
  return encoder.encode(animation);
}

Iterable<img.Image> _resampleFrames(
  List<img.Image> frames,
  int frameRate,
) sync* {
  final totalDurationMs = frames.fold<int>(
    0,
    (total, frame) => total + frame.frameDuration,
  );
  final outputCount = (totalDurationMs * frameRate / 1000).round();
  if (outputCount > 600) {
    throw const UgoiraFormatException('当前帧率会生成超过 600 帧，请选择较低帧率。');
  }
  final count = outputCount.clamp(1, 600);
  final sourceEnds = <int>[];
  var elapsed = 0;
  for (final frame in frames) {
    elapsed += frame.frameDuration;
    sourceEnds.add(elapsed);
  }

  var sourceIndex = 0;
  var previousEndMs = 0;
  for (var index = 0; index < count; index++) {
    final sampleTime = (index * totalDurationMs / count).floor();
    while (sourceIndex < sourceEnds.length - 1 &&
        sampleTime >= sourceEnds[sourceIndex]) {
      sourceIndex++;
    }
    // 按帧结束时间取整，避免 24 / 30 FPS 的舍入误差逐帧累积。
    final endMs = ((index + 1) * totalDurationMs / count).round();
    yield img.Image.from(frames[sourceIndex], noAnimation: true)
      ..frameDuration = endMs - previousEndMs;
    previousEndMs = endMs;
  }
}

Uint8List _encodeGif(Iterable<img.Image> frames) {
  final encoder = img.GifEncoder(
    repeat: 0,
    numColors: 256,
    quantizerType: img.QuantizerType.octree,
    dither: img.DitherKernel.none,
  );
  // GIF 以 10 ms 为单位，按累计时长取整。保留原有的 20 ms 最短帧时长。
  var elapsedMs = 0;
  var writtenCs = 0;
  for (final frame in frames) {
    elapsedMs += frame.frameDuration.clamp(20, 60000);
    final endCs = (elapsedMs / 10).round();
    encoder.addFrame(frame, duration: endCs - writtenCs);
    writtenCs = endCs;
  }
  final bytes = encoder.finish();
  if (bytes == null || bytes.isEmpty) {
    throw const UgoiraFormatException('GIF 编码没有产生数据。');
  }
  return bytes;
}
