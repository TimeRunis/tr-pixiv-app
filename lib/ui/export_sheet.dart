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
  Uint8List? _webpBytes;
  Uint8List? _gifBytes;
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

  Future<void> _sendWebp() => _runBusy('send-webp', '正在生成 WebP…', () async {
    final bytes =
        _webpBytes ??
        await widget.exporter.encodeWebpWithSettings(
          widget.package,
          scale: _scale,
          frameRate: _outputFrameRate,
        );
    if (!mounted) return null;
    setState(() {
      _webpBytes = bytes;
      _busyLabel = _usesMobileSharing ? '正在转发…' : '正在复制…';
    });
    await widget.exporter.copyWebp(bytes, fileName: '$_baseName.webp');
    return _usesMobileSharing ? null : '已复制';
  });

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
      _error = null;
      _status = null;
    });
  }

  Future<void> _makeGifAndSave() =>
      _runBusy('gif', _gifBytes == null ? '正在生成 GIF…' : '请选择保存位置…', () async {
        var bytes = _gifBytes;
        if (bytes == null) {
          bytes = await widget.exporter.encodeGif(
            widget.package,
            scale: _scale,
            frameRate: _outputFrameRate,
          );
          if (!mounted) return null;
          setState(() {
            _gifBytes = bytes;
            _busyLabel = '请选择保存位置…';
          });
        }
        final path = await _pickAndSave(bytes, 'gif');
        return path == null ? null : '已保存';
      });

  Future<String?> _pickAndSave(Uint8List bytes, String extension) async {
    final isGif = extension == 'gif';
    final mime = isGif ? 'image/gif' : 'image/webp';
    final fileName = '$_baseName.$extension';
    if (Platform.isAndroid) {
      return saveBytesOnAndroid(bytes, fileName: fileName, mimeType: mime);
    }
    final location = await getSaveLocation(
      suggestedName: fileName,
      acceptedTypeGroups: [
        XTypeGroup(
          label: isGif ? 'GIF 动图' : 'WebP 动图',
          extensions: [extension],
          mimeTypes: [mime],
          uniformTypeIdentifiers: [
            isGif ? 'com.compuserve.gif' : 'org.webmproject.webp',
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
    final bytes = _tab == 0 ? _webpBytes : _gifBytes;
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
                TrTabs(const ['WebP', 'GIF'], _tab, (index) {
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
                if (_tab == 0)
                  _buildWebpActions()
                else
                  TrButton(
                    bytes == null ? '生成并保存' : '保存',
                    icon: LucideIcons.download,
                    loading: _isBusy('gif'),
                    onPressed: _busy ? null : _makeGifAndSave,
                  ),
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
      gap: 12,
      maxColumns: 2,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            TrText('缩放尺寸', style: caption),
            TrSelect<double>(
              options: {0.5: '50%', 0.75: '75%', 1: '100%'},
              value: _scale,
              onChanged: _busy
                  ? null
                  : (value) => _changeSettings(scale: value),
            ),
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
              },
              value: _frameRate,
              onChanged: _busy
                  ? null
                  : (value) => _changeSettings(frameRate: value),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWebpActions() {
    final action = _usesMobileSharing ? '转发' : '复制';
    final send = TrButton(
      _webpBytes == null ? '生成并$action' : action,
      icon: _usesMobileSharing ? LucideIcons.share2 : LucideIcons.copy,
      loading: _isBusy('send-webp'),
      onPressed: _busy ? null : _sendWebp,
    );
    if (_webpBytes == null) return send;
    return Row(
      spacing: 10,
      children: [
        Expanded(child: send),
        Expanded(
          child: TrButton(
            '保存',
            style: TrButtonStyle.secondary,
            icon: LucideIcons.download,
            loading: _isBusy('save-webp'),
            onPressed: _busy ? null : _saveCachedWebp,
          ),
        ),
      ],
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
