import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/controllers/app_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/services/local_files.dart';
import '../../../data/pixiv_cache.dart';
import 'cache_row.dart';

class CacheSettingsCard extends StatefulWidget {
  const CacheSettingsCard({super.key, required this.controller});

  final AppController controller;

  @override
  State<CacheSettingsCard> createState() => _CacheSettingsCardState();
}

class _CacheSettingsCardState extends State<CacheSettingsCard> {
  CacheStats? _stats;
  String? _busyKind;
  bool _folderBusy = false;
  bool _limitBusy = false;
  String? _folderError;
  String? _limitError;
  late final TextEditingController _imageLimit;
  late final TextEditingController _ugoiraLimit;

  bool get _busy => _busyKind != null || _folderBusy || _limitBusy;

  @override
  void initState() {
    super.initState();
    _imageLimit = TextEditingController(
      text: _limitText(widget.controller.cache.imageLimit),
    );
    _ugoiraLimit = TextEditingController(
      text: _limitText(widget.controller.cache.ugoiraLimit),
    );
    _refresh();
  }

  @override
  void dispose() {
    _imageLimit.dispose();
    _ugoiraLimit.dispose();
    super.dispose();
  }

  String _limitText(int bytes) =>
      bytes <= 0 ? '' : '${(bytes / (1024 * 1024)).round()}';

  Future<void> _refresh() async {
    final stats = await widget.controller.cache.stats();
    if (mounted) setState(() => _stats = stats);
  }

  Future<void> _clear(String kind) async {
    if (_busy) return;
    setState(() => _busyKind = kind);
    try {
      if (kind == 'images') {
        await widget.controller.cache.clearImages();
      } else if (kind == 'ugoira') {
        await widget.controller.cache.clearUgoira();
      } else {
        await widget.controller.cache.clearAll();
      }
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      await _refresh();
      if (mounted) {
        showTrToast(context, switch (kind) {
          'images' => '图片缓存已清理。',
          'ugoira' => '动图缓存已清理。',
          _ => '全部缓存已清理。',
        });
      }
    } finally {
      if (mounted) setState(() => _busyKind = null);
    }
  }

  Future<void> _openFolder() async {
    final path = widget.controller.cacheDirectoryPath;
    if (path == null) return;
    final opened = await openLocalDirectory(path);
    if (!opened && mounted) {
      showTrToast(context, '无法打开缓存文件夹，请检查路径后重试。');
    }
  }

  Future<void> _changeFolder() async {
    if (_busy) return;
    String? path;
    try {
      path = await widget.controller.pickCacheDirectory();
    } catch (_) {
      if (mounted) {
        setState(() => _folderError = '无法打开系统的文件夹选择器。');
      }
      return;
    }
    if (path == null || !mounted) return;
    final current = widget.controller.cacheDirectoryPath;
    if (current != null && path.trim() == current.trim()) {
      showTrToast(context, '已经是当前缓存文件夹。');
      return;
    }
    final confirmed = await showTrConfirm(
      context,
      '更改缓存文件夹？',
      '现有缓存文件会复制迁移到新位置，全部成功后才切换到新文件夹。\n\n$path',
      '迁移并切换',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _folderBusy = true;
      _folderError = null;
    });
    try {
      final result = await widget.controller.relocateCacheDirectory(path);
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      showTrToast(
        context,
        result.changed
            ? '缓存文件夹已更改，已迁移 ${result.files} 个文件（${formatBytes(result.bytes)}）。'
            : '缓存文件夹没有变化。',
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _folderError = error is CacheMigrationException
              ? error.message
              : '更改缓存文件夹失败，原缓存仍保留：$error';
        });
      }
    } finally {
      if (mounted) setState(() => _folderBusy = false);
    }
  }

  Future<void> _applyLimits() async {
    if (_busy) return;
    int? parse(TextEditingController controller) {
      final raw = controller.text.trim();
      if (raw.isEmpty) return 0;
      final value = int.tryParse(raw);
      return value == null || value < 0 ? null : value;
    }

    final image = parse(_imageLimit);
    final ugoira = parse(_ugoiraLimit);
    if (image == null || ugoira == null) {
      setState(() {
        _limitError = '请输入不小于 0 的整数 MB；留空或填 0 表示不限制。';
      });
      return;
    }
    setState(() {
      _limitBusy = true;
      _limitError = null;
      _folderError = null;
    });
    try {
      await widget.controller.setCacheLimits(
        imageMegabytes: image,
        ugoiraMegabytes: ugoira,
      );
      if (!mounted) return;
      _imageLimit.text = _limitText(widget.controller.cache.imageLimit);
      _ugoiraLimit.text = _limitText(widget.controller.cache.ugoiraLimit);
      await _refresh();
      if (mounted) showTrToast(context, '缓存大小上限已更新。');
    } catch (error) {
      if (mounted) {
        setState(() => _limitError = '保存缓存大小上限失败：$error');
      }
    } finally {
      if (mounted) setState(() => _limitBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final controller = widget.controller;
    final enabled = controller.cache.enabled;
    final stats = _stats ?? CacheStats.empty;
    if (!enabled) {
      return TrCard(
        padding: const EdgeInsets.all(14),
        child: TrText('当前环境未启用磁盘缓存。', style: ui.caption),
      );
    }
    final path = controller.cacheDirectoryPath ?? '';
    final imageLimit = controller.cacheImageLimitMb;
    final ugoiraLimit = controller.cacheUgoiraLimitMb;
    final imageLabel = imageLimit <= 0 ? '不限' : '$imageLimit MB';
    final ugoiraLabel = ugoiraLimit <= 0 ? '不限' : '$ugoiraLimit MB';
    return TrCard(
      padding: const EdgeInsets.all(6),
      child: TrColumn(
        padding: EdgeInsets.zero,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 0,
        children: [
          TrColumn(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Row(
                children: [
                  TrIcon(
                    LucideIcons.folderOpen,
                    size: 16,
                    color: context.accent,
                  ),
                  SizedBox(width: adaptive.space(8)),
                  TrText(
                    '缓存文件夹',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: ui.ink,
                    ),
                  ),
                ],
              ),
              TrText(
                path.isEmpty ? '未设置' : path,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: ui.caption.copyWith(height: 1.45),
              ),
              if (controller.cacheWarning != null)
                Padding(
                  padding: EdgeInsets.only(top: adaptive.space(2)),
                  child: TrNotice(
                    controller.cacheWarning!,
                    tone: TrTone.danger,
                  ),
                ),
              Padding(
                padding: EdgeInsets.only(top: adaptive.space(4)),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TrButton(
                      '打开文件夹',
                      style: TrButtonStyle.secondary,
                      icon: LucideIcons.folderOpen,
                      onPressed: _busy ? null : _openFolder,
                    ),
                    TrButton(
                      '更改文件夹',
                      style: TrButtonStyle.secondary,
                      icon: LucideIcons.folderInput,
                      loading: _folderBusy,
                      onPressed: _busy ? null : _changeFolder,
                    ),
                  ],
                ),
              ),
              if (_folderError != null)
                Padding(
                  padding: EdgeInsets.only(top: adaptive.space(2)),
                  child: TrNotice(_folderError!, tone: TrTone.danger),
                ),
            ],
          ),
          const TrDivider(),
          CacheRow(
            title: '图片缓存',
            subtitle: '缩略图与原图 · ${stats.imageFiles} 个文件',
            bytes: stats.imageBytes,
            busy: _busyKind == 'images',
            onClear: stats.imageFiles == 0 || _busy
                ? null
                : () => _clear('images'),
          ),
          const TrDivider(),
          CacheRow(
            title: '动图缓存',
            subtitle: 'Ugoira 帧包 · ${stats.ugoiraFiles} 个文件',
            bytes: stats.ugoiraBytes,
            busy: _busyKind == 'ugoira',
            onClear: stats.ugoiraFiles == 0 || _busy
                ? null
                : () => _clear('ugoira'),
          ),
          const TrDivider(),
          TrColumn(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              TrText(
                '缓存大小上限',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ui.ink,
                ),
              ),
              TrText(
                '默认不限制。留空或填 0 表示不限制；超过上限时自动清理最久未使用的缓存文件。',
                style: ui.caption.copyWith(height: 1.5),
              ),
              Padding(
                padding: EdgeInsets.only(top: adaptive.space(6)),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: adaptive.componentSize(152),
                      child: TrInput(
                        controller: _imageLimit,
                        label: '图片上限 (MB)',
                        hint: '不限',
                        keyboardType: TextInputType.number,
                        enabled: !_busy,
                        onSubmitted: (_) => _applyLimits(),
                      ),
                    ),
                    SizedBox(
                      width: adaptive.componentSize(152),
                      child: TrInput(
                        controller: _ugoiraLimit,
                        label: '动图上限 (MB)',
                        hint: '不限',
                        keyboardType: TextInputType.number,
                        enabled: !_busy,
                        onSubmitted: (_) => _applyLimits(),
                      ),
                    ),
                    TrButton(
                      '应用上限',
                      style: TrButtonStyle.secondary,
                      icon: LucideIcons.check,
                      loading: _limitBusy,
                      onPressed: _busy ? null : _applyLimits,
                    ),
                  ],
                ),
              ),
              if (_limitError != null)
                Padding(
                  padding: EdgeInsets.only(top: adaptive.space(4)),
                  child: TrNotice(_limitError!, tone: TrTone.danger),
                ),
            ],
          ),
          const TrDivider(),
          Padding(
            padding: EdgeInsets.fromLTRB(
              adaptive.space(12),
              adaptive.space(10),
              adaptive.space(6),
              adaptive.space(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TrText(
                    '共占用 ${formatBytes(stats.totalBytes)} · 图片上限 $imageLabel · 动图上限 $ugoiraLabel',
                    style: ui.caption.copyWith(height: 1.45),
                  ),
                ),
                TextButton(
                  onPressed: stats.totalFiles == 0 || _busy
                      ? null
                      : () => _clear('all'),
                  child: TrText(
                    _busyKind == 'all' ? '清理中…' : '全部清理',
                    autoContrast: false,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
