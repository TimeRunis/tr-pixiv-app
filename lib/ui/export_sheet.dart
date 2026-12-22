import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

import 'dart:io' show Platform;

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

  String get _webpActionLabel =>
      _usesMobileSharing ? '转发动态 WebP…' : '复制 WebP 转发';

  int _tab = 0;
  double _webpScale = 1;
  int _webpFrameRate = 0;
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

  Future<void> _makeWebpAndCopy() => _runBusy(
    'make-webp',
    '正在内存中合成动态 WebP…',
    () async {
      final bytes =
          _webpBytes ??
          await widget.exporter.encodeWebpWithSettings(
            widget.package,
            scale: _webpScale,
            frameRate: _webpFrameRate == 0 ? null : _webpFrameRate,
          );
      if (!mounted) return null;
      if (_webpBytes == null) setState(() => _webpBytes = bytes);
      setState(() => _busyLabel = _usesMobileSharing ? '正在准备转发…' : '正在写入剪贴板…');
      await widget.exporter.copyWebp(bytes, fileName: '$_baseName.webp');
      if (!mounted) return null;
      return _usesMobileSharing
          ? '已打开系统转发面板（${formatBytes(bytes.length)}）。'
          : '动态 WebP 已复制（${formatBytes(bytes.length)}），可粘贴或作为附件发送。';
    },
  );

  Future<void> _copyCachedWebp() => _runBusy(
    'copy-webp',
    _usesMobileSharing ? '正在准备转发…' : '正在写入剪贴板…',
    () async {
      final bytes = _webpBytes;
      if (bytes == null) return null;
      await widget.exporter.copyWebp(bytes, fileName: '$_baseName.webp');
      return _usesMobileSharing
          ? '已打开系统转发面板（${formatBytes(bytes.length)}）。'
          : '动态 WebP 已复制（${formatBytes(bytes.length)}），可粘贴或作为附件发送。';
    },
  );

  Future<void> _saveCachedWebp() => _runBusy('save-webp', '请选择保存位置…', () async {
    final bytes = _webpBytes;
    if (bytes == null) return null;
    final path = await _pickAndSave(bytes, 'webp');
    return path == null ? null : 'WebP 已保存：$path';
  });

  void _changeWebpScale(double value) {
    if (_webpScale == value) return;
    setState(() {
      _webpScale = value;
      _webpBytes = null;
      _error = null;
      _status = null;
    });
  }

  void _changeWebpFrameRate(int value) {
    if (_webpFrameRate == value) return;
    setState(() {
      _webpFrameRate = value;
      _webpBytes = null;
      _error = null;
      _status = null;
    });
  }

  Future<void> _makeGifAndSave() => _runBusy(
    'gif',
    _gifBytes == null ? '正在内存中合成 GIF…' : '请选择保存位置…',
    () async {
      var bytes = _gifBytes;
      if (bytes == null) {
        bytes = await widget.exporter.encodeGif(widget.package);
        if (!mounted) return null;
        setState(() => _gifBytes = bytes);
        setState(() => _busyLabel = '请选择保存位置…');
      }
      final path = await _pickAndSave(bytes, 'gif');
      return path == null ? null : 'GIF 已保存：$path';
    },
  );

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
    final artwork = widget.artwork;
    final package = widget.package;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 10, 4),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: context.selectionTint,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  LucideIcons.clapperboard,
                  size: 18,
                  color: context.accent,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TrText(
                      '导出与转发动图',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: ui.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    TrText('全程在内存中转换，不创建临时文件', style: ui.caption),
                  ],
                ),
              ),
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
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TrText(
                  artwork.displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ui.ink,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 5),
                TrText(
                  '${artwork.displayAuthor} · pixiv #${artwork.id}',
                  style: ui.caption,
                ),
                const SizedBox(height: 13),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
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
                TrCard(
                  padding: const EdgeInsets.all(4),
                  child: TrTabs(const ['动态 WebP', 'GIF 动图'], _tab, (index) {
                    if (_busy || index == _tab) return;
                    setState(() {
                      _tab = index;
                      _error = null;
                      _status = null;
                    });
                  }),
                ),
                const SizedBox(height: 16),
                if (_tab == 0)
                  _buildWebpTab(context)
                else
                  _buildGifTab(context),
                if (_busy) ...[
                  const SizedBox(height: 16),
                  TrProgress(label: _busyLabel),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  TrNotice(_error!, tone: TrTone.danger),
                ],
                if (_status != null) ...[
                  const SizedBox(height: 14),
                  TrNotice(_status!, tone: TrTone.success),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWebpTab(BuildContext context) {
    final ui = context.ui;
    final bytes = _webpBytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrText(
          _usesMobileSharing
              ? '把全部帧合成为循环播放的动态 WebP，再通过系统转发面板发送。'
              : '把全部帧合成为循环播放的动态 WebP，复制后可直接粘贴或作为附件发送。',
          style: ui.caption.copyWith(fontSize: 13, height: 1.6),
        ),
        const SizedBox(height: 12),
        TrCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TrText('缩放尺寸', style: ui.caption),
                    const SizedBox(height: 5),
                    TrSelect<double>(
                      options: {0.5: '50%', 0.75: '75%', 1: '100%'},
                      value: _webpScale,
                      onChanged: _busy ? null : _changeWebpScale,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TrText('输出帧率', style: ui.caption),
                    const SizedBox(height: 5),
                    TrSelect<int>(
                      options: const {
                        0: '原始帧率',
                        15: '15 FPS',
                        24: '24 FPS',
                        30: '30 FPS',
                      },
                      value: _webpFrameRate,
                      onChanged: _busy ? null : _changeWebpFrameRate,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (bytes != null) ...[
          const SizedBox(height: 14),
          _BytesPreview(bytes: bytes, label: '动态 WebP 预览'),
          const SizedBox(height: 8),
          TrText(
            '已生成 ${formatBytes(bytes.length)} · '
            '${(_webpScale * 100).round()}% · '
            '${_webpFrameRate == 0 ? '原始帧率' : '$_webpFrameRate FPS'} · 循环播放',
            style: ui.caption,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TrButton(
                  _webpActionLabel,
                  icon: LucideIcons.copy,
                  loading: _isBusy('copy-webp'),
                  onPressed: _busy ? null : _copyCachedWebp,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TrButton(
                  '保存 WebP…',
                  style: TrButtonStyle.secondary,
                  icon: LucideIcons.download,
                  loading: _isBusy('save-webp'),
                  onPressed: _busy ? null : _saveCachedWebp,
                ),
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 14),
          TrButton(
            _usesMobileSharing ? '生成 WebP 并转发' : '生成 WebP 并复制转发',
            icon: LucideIcons.copy,
            loading: _isBusy('make-webp'),
            onPressed: _busy ? null : _makeWebpAndCopy,
          ),
        ],
        const SizedBox(height: 12),
        TrText(
          '个别只接受静态图的应用可能会把动态 WebP 当成首帧。若粘贴后不动，请改用「保存」把文件发给对方。',
          style: ui.caption.copyWith(height: 1.55),
        ),
      ],
    );
  }

  Widget _buildGifTab(BuildContext context) {
    final ui = context.ui;
    final bytes = _gifBytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrText(
          'GIF 兼容性最好，适合分享到只接受 GIF 的聊天软件或编辑器。帧时长沿用 pixiv Ugoira 的元数据，全部帧在内存中合成后，再由你选择保存位置。',
          style: ui.caption.copyWith(fontSize: 13, height: 1.6),
        ),
        if (bytes != null) ...[
          const SizedBox(height: 14),
          _BytesPreview(bytes: bytes, label: 'GIF 动图预览'),
          const SizedBox(height: 8),
          TrText('已生成 ${formatBytes(bytes.length)} · 循环播放', style: ui.caption),
          const SizedBox(height: 12),
          TrButton(
            '保存 GIF 到…',
            icon: LucideIcons.download,
            loading: _isBusy('gif'),
            onPressed: _busy ? null : _makeGifAndSave,
          ),
        ] else ...[
          const SizedBox(height: 14),
          TrButton(
            '生成 GIF 并保存…',
            icon: LucideIcons.download,
            loading: _isBusy('gif'),
            onPressed: _busy ? null : _makeGifAndSave,
          ),
        ],
        const SizedBox(height: 12),
        TrText(
          'GIF 只有 256 色，画质与体积会和 WebP 不同。只有在你确认保存位置后，才会写入磁盘。',
          style: ui.caption.copyWith(height: 1.55),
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
              '当前预览组件无法播放这个动图，仍可复制或保存文件。',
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
