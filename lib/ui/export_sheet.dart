import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../core/formatters.dart';
import '../core/pixiv_link.dart';
import '../data/android_file_saver.dart';
import '../data/models.dart';
import '../data/pixiv_client.dart';
import '../data/ugoira_codec.dart';
import '../data/ugoira_exporter.dart';

Future<void> showUgoiraExportSheet(
  BuildContext context, {
  required Artwork artwork,
  required UgoiraPackage package,
  required UgoiraExporter exporter,
}) => showDialog<void>(
  context: context,
  builder: (dialogContext) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 548,
        maxHeight: MediaQuery.sizeOf(dialogContext).height - 32,
      ),
      child: _UgoiraExportPanel(
        artwork: artwork,
        package: package,
        exporter: exporter,
      ),
    ),
  ),
);

class _UgoiraExportPanel extends StatefulWidget {
  const _UgoiraExportPanel({
    required this.artwork,
    required this.package,
    required this.exporter,
  });

  final Artwork artwork;
  final UgoiraPackage package;
  final UgoiraExporter exporter;

  @override
  State<_UgoiraExportPanel> createState() => _UgoiraExportPanelState();
}

class _UgoiraExportPanelState extends State<_UgoiraExportPanel> {
  bool get _usesMobileSharing =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  int _tab = 0;
  double _scale = 1;
  int _frameRate = 0;
  int? get _outputFrameRate => _frameRate == 0 ? null : _frameRate;
  String get _originalFrameRateLabel {
    final value = widget.package.originalFrameRate;
    if (value <= 0) return '未知';
    return '${value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')} FPS';
  }

  Uint8List? _webpBytes;
  Uint8List? _gifBytes;
  Uint8List? _mp4Bytes;
  bool _busy = false;
  String _busyAction = '';
  String _busyLabel = '';
  String? _error;
  String? _status;

  late final String _baseName = safeArtworkFileName(
    widget.artwork.title,
    widget.artwork.id,
  );

  bool _isBusy(String action) => _busy && _busyAction == action;

  Future<void> _runBusy(
    String action,
    String label,
    Future<String?> Function() work,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _busyAction = action;
      _busyLabel = label;
      _error = null;
      _status = null;
    });
    try {
      final message = await work();
      if (mounted && message != null) {
        setState(() => _status = message);
      }
    } catch (error) {
      if (mounted) setState(() => _error = _errorText(error));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyAction = '';
          _busyLabel = '';
        });
      }
    }
  }

  String _errorText(Object error) {
    if (error is PixivException || error is UgoiraFormatException) {
      return error.toString();
    }
    return errorMessage(error);
  }

  Future<void> _convertWebp() =>
      _runBusy('convert-webp', '正在转换 WebP…', () async {
        final bytes = await widget.exporter.encodeWebpWithSettings(
          widget.package,
          scale: _scale,
          frameRate: _outputFrameRate,
        );
        if (mounted) setState(() => _webpBytes = bytes);
        return '已转换';
      });

  Future<void> _copyCached(String extension) => _runBusy(
    'copy-$extension',
    '正在复制…',
    () async {
      final bytes = switch (extension) {
        'webp' => _webpBytes,
        'gif' => _gifBytes,
        'mp4' => _mp4Bytes,
        _ => null,
      };
      if (bytes == null) return null;
      await widget.exporter.copyBytes(bytes, fileName: '$_baseName.$extension');
      return '已复制';
    },
  );

  Future<void> _saveCachedWebp() => _runBusy('save-webp', '请选择保存位置…', () async {
    final bytes = _webpBytes;
    if (bytes == null) return null;
    final path = await _pickAndSave(bytes, 'webp');
    return path == null ? null : '已保存';
  });

  void _changeSettings({double? scale, int? frameRate}) {
    final newScale = scale ?? _scale;
    final newFrameRate = frameRate ?? _frameRate;
    if (_busy || (newScale == _scale && newFrameRate == _frameRate)) return;
    setState(() {
      _scale = newScale;
      _frameRate = newFrameRate;
      _webpBytes = null;
      _gifBytes = null;
      _mp4Bytes = null;
      _error = null;
      _status = null;
    });
  }

  Future<void> _convertFormat(String extension) => _runBusy(
    'convert-$extension',
    '正在转换 ${extension.toUpperCase()}…',
    () async {
      final bytes = extension == 'gif'
          ? await widget.exporter.encodeGif(
              widget.package,
              scale: _scale,
              frameRate: _outputFrameRate,
            )
          : await widget.exporter.encodeMp4(
              widget.package,
              scale: _scale,
              frameRate: _outputFrameRate,
            );
      if (mounted) {
        setState(() {
          if (extension == 'gif') {
            _gifBytes = bytes;
          } else {
            _mp4Bytes = bytes;
          }
        });
      }
      return '已转换';
    },
  );

  Future<void> _saveCached(String extension) =>
      _runBusy('save-$extension', '请选择保存位置…', () async {
        final bytes = extension == 'gif' ? _gifBytes : _mp4Bytes;
        if (bytes == null) return null;
        final path = await _pickAndSave(bytes, extension);
        return path == null ? null : '已保存';
      });

  Future<String?> _pickAndSave(Uint8List bytes, String extension) async {
    final mime = switch (extension) {
      'gif' => 'image/gif',
      'mp4' => 'video/mp4',
      _ => 'image/webp',
    };
    final fileName = '$_baseName.$extension';
    if (Platform.isAndroid) {
      return saveBytesOnAndroid(bytes, fileName: fileName, mimeType: mime);
    }
    final location = await getSaveLocation(
      suggestedName: fileName,
      acceptedTypeGroups: [
        XTypeGroup(
          label: switch (extension) {
            'gif' => 'GIF 动图',
            'mp4' => 'MP4 视频',
            _ => 'WebP 动图',
          },
          extensions: [extension],
          mimeTypes: [mime],
          uniformTypeIdentifiers: [
            switch (extension) {
              'gif' => 'com.compuserve.gif',
              'mp4' => 'public.mpeg-4',
              _ => 'org.webmproject.webp',
            },
          ],
        ),
      ],
      confirmButtonText: '保存',
    );
    if (location == null) return null;
    final file = XFile.fromData(bytes, mimeType: mime, name: fileName);
    await file.saveTo(location.path);
    return location.path;
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final package = widget.package;
    final bytes = switch (_tab) {
      0 => _webpBytes,
      1 => _gifBytes,
      _ => _mp4Bytes,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 10, 4),
          child: Row(
            children: [
              Expanded(child: TrText('导出动图', style: ui.title)),
              TrToolButton(
                LucideIcons.x,
                '关闭',
                () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StatPill(
                      icon: LucideIcons.layers,
                      label: '${package.frameCount} 帧',
                    ),
                    _StatPill(
                      icon: LucideIcons.maximize,
                      label: '${package.width} × ${package.height}',
                    ),
                    _StatPill(
                      icon: LucideIcons.clock,
                      label: formatDuration(package.totalDurationMs),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TrTabs(const ['WebP', 'GIF', 'MP4'], _tab, (index) {
                  if (_busy || index == _tab) return;
                  setState(() {
                    _tab = index;
                    _error = null;
                    _status = null;
                  });
                }),
                const SizedBox(height: 16),
                _buildSettings(context),
                if (bytes != null) ...[
                  const SizedBox(height: 16),
                  if (_tab == 2)
                    _VideoBytesPreview(bytes: bytes)
                  else
                    _BytesPreview(
                      bytes: bytes,
                      label: _tab == 0 ? '动态 WebP 预览' : 'GIF 动图预览',
                    ),
                  const SizedBox(height: 8),
                  TrText(
                    [formatBytes(bytes.length), ?_status].join(' · '),
                    style: ui.caption,
                  ),
                ],
                const SizedBox(height: 16),
                if (_tab == 0) _buildWebpActions(),
                if (_tab == 1 || _tab == 2) _buildFormatActions(),
                if (_busy) ...[
                  const SizedBox(height: 16),
                  TrProgress(label: _busyLabel),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  TrNotice(_error!, tone: TrTone.danger),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSettings(BuildContext context) {
    final caption = context.ui.caption;
    return TrGrid(
      minWidth: 124,
      gap: context.trAdaptive.space(12),
      maxColumns: 2,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            TrText('缩放尺寸', style: caption),
            TrSelect<double>(
              options: {.25: '25%', .5: '50%', .75: '75%', 1: '100%'},
              value: _scale,
              onChanged: _busy
                  ? null
                  : (value) => _changeSettings(scale: value),
            ),
            TrText('支持 25%–100% 自定义尺寸', style: caption),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            TrText('输出帧率', style: caption),
            TrSelect<int>(
              options: const {
                0: '原始帧率',
                15: '15 FPS',
                24: '24 FPS',
                30: '30 FPS',
                60: '60 FPS',
              },
              value: _frameRate,
              onChanged: _busy
                  ? null
                  : (value) => _changeSettings(frameRate: value),
            ),
            TrText('原动图帧率：$_originalFrameRateLabel', style: caption),
            TrSlider(
              value:
                  (_frameRate == 0
                          ? widget.package.originalFrameRate.round().clamp(
                              1,
                              60,
                            )
                          : _frameRate)
                      .toDouble(),
              min: 1,
              max: 60,
              divisions: 59,
              label:
                  '${_frameRate == 0 ? widget.package.originalFrameRate.round() : _frameRate} FPS',
              onChanged: _busy || _frameRate == 0
                  ? null
                  : (value) => _changeSettings(frameRate: value.round()),
            ),
            TrText('滑动可自定义 1–60 FPS', style: caption),
          ],
        ),
      ],
    );
  }

  Widget _buildWebpActions() {
    if (_webpBytes == null) {
      return TrButton(
        '转换',
        icon: LucideIcons.refreshCw,
        loading: _isBusy('convert-webp'),
        onPressed: _busy ? null : _convertWebp,
      );
    }
    final share = TrButton(
      '转发',
      style: TrButtonStyle.secondary,
      icon: LucideIcons.share2,
      loading: _isBusy('share-webp'),
      onPressed: _busy ? null : () => _shareCached('webp'),
    );
    final copy = TrButton(
      '复制',
      style: TrButtonStyle.secondary,
      icon: LucideIcons.copy,
      loading: _isBusy('copy-webp'),
      onPressed: _busy ? null : () => _copyCached('webp'),
    );
    final save = TrButton(
      '保存',
      style: TrButtonStyle.secondary,
      icon: LucideIcons.download,
      loading: _isBusy('save-webp'),
      onPressed: _busy ? null : _saveCachedWebp,
    );
    final actions = <Widget>[share, if (!_usesMobileSharing) copy, save];
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 430
          ? Column(spacing: 10, children: actions)
          : Row(
              spacing: 10,
              children: [for (final action in actions) Expanded(child: action)],
            ),
    );
  }

  Future<void> _shareCached(String extension) =>
      _runBusy('share-$extension', '正在转发…', () async {
        final bytes = switch (extension) {
          'webp' => _webpBytes,
          'gif' => _gifBytes,
          'mp4' => _mp4Bytes,
          _ => null,
        };
        if (bytes == null) return null;
        final mime = switch (extension) {
          'gif' => 'image/gif',
          'mp4' => 'video/mp4',
          _ => 'image/webp',
        };
        await widget.exporter.shareBytes(
          bytes,
          fileName: '$_baseName.$extension',
          mimeType: mime,
        );
        return '已打开转发面板';
      });

  Widget _buildFormatActions() {
    final extension = _tab == 1 ? 'gif' : 'mp4';
    final bytes = extension == 'gif' ? _gifBytes : _mp4Bytes;
    if (bytes == null) {
      return TrButton(
        '转换',
        icon: LucideIcons.refreshCw,
        loading: _isBusy('convert-$extension'),
        onPressed: _busy ? null : () => _convertFormat(extension),
      );
    }
    final share = TrButton(
      '转发',
      style: TrButtonStyle.secondary,
      icon: LucideIcons.share2,
      loading: _isBusy('share-$extension'),
      onPressed: _busy ? null : () => _shareCached(extension),
    );
    final copy = TrButton(
      '复制',
      style: TrButtonStyle.secondary,
      icon: LucideIcons.copy,
      loading: _isBusy('copy-$extension'),
      onPressed: _busy ? null : () => _copyCached(extension),
    );
    final save = TrButton(
      '保存',
      icon: LucideIcons.download,
      loading: _isBusy('save-$extension'),
      onPressed: _busy ? null : () => _saveCached(extension),
    );
    final actions = <Widget>[share, if (!_usesMobileSharing) copy, save];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 430) {
          return Column(spacing: 10, children: actions);
        }
        return Row(
          spacing: 10,
          children: [for (final action in actions) Expanded(child: action)],
        );
      },
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ui.soft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: ui.muted),
          const SizedBox(width: 5),
          TrText(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: ui.ink,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _BytesPreview extends StatelessWidget {
  const _BytesPreview({required this.bytes, required this.label});

  final Uint8List bytes;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    height: 190,
    decoration: BoxDecoration(
      color: const Color(0xff111315),
      borderRadius: BorderRadius.circular(14),
    ),
    clipBehavior: Clip.antiAlias,
    child: Center(
      child: Image.memory(
        bytes,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        semanticLabel: label,
        errorBuilder: (_, _, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.imageOff, size: 24, color: Colors.white70),
            const SizedBox(height: 8),
            TrText(
              '无法预览，仍可保存',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, height: 1.45),
              background: const Color(0xff111315),
            ),
          ],
        ),
      ),
    ),
  );
}

class _VideoBytesPreview extends StatelessWidget {
  const _VideoBytesPreview({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => Container(
    height: 190,
    decoration: BoxDecoration(
      color: const Color(0xff111315),
      borderRadius: BorderRadius.circular(context.trAdaptive.componentSize(14)),
    ),
    child: Center(
      child: TrColumn(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Icon(
            LucideIcons.video,
            size: context.trAdaptive.componentSize(28),
            color: Colors.white70,
          ),
          TrText(
            'MP4 已生成，可保存到设备',
            background: const Color(0xff111315),
            style: const TextStyle(fontSize: 12),
          ),
          TrText(
            formatBytes(bytes.length),
            background: const Color(0xff111315),
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    ),
  );
}
