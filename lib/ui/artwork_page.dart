import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerCancelEvent,
        PointerDownEvent,
        PointerMoveEvent,
        PointerScrollEvent,
        PointerSignalEvent,
        PointerUpEvent,
        PointerDeviceKind,
        kPrimaryMouseButton;
import 'package:flutter/foundation.dart'
    show compute, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, SystemChrome, SystemUiMode;
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart' show Window, WindowManager;

import '../app.dart';
import '../core/formatters.dart';
import '../core/pixiv_link.dart';
import '../data/artwork_image_exporter.dart';
import '../data/models.dart';
import '../data/pixiv_cache.dart';
import '../data/pixiv_client.dart';
import '../data/ugoira_codec.dart';
import 'author_page.dart';
import 'export_sheet.dart';
import 'login_sheet.dart';
import 'search_page.dart';
import 'widgets.dart';
import 'window_chrome.dart';

const _viewerBackground = Color(0xff0f1115);
const _darkPillColor = Color(0xd916191e);

class ArtworkPage extends StatefulWidget {
  const ArtworkPage({super.key, required this.artworkId, this.preview});

  final String artworkId;
  final Artwork? preview;

  @override
  State<ArtworkPage> createState() => _ArtworkPageState();
}

class _ArtworkPageState extends State<ArtworkPage> {
  bool get _isMobile =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  ArtworkDetail? _detail;
  List<ArtworkPageImage> _pages = const [];
  Set<int> _cachedOriginalPageIndexes = <int>{};
  Set<int> _cachedRegularPageIndexes = <int>{};
  UgoiraMeta? _meta;
  UgoiraPackage? _ugoira;

  bool _started = false;
  bool _loading = true;
  String? _error;
  bool _mediaLoading = false;
  String? _mediaError;

  bool _ugoiraLoading = false;
  String? _ugoiraError;
  double? _downloadProgress;
  bool _ugoiraFromCache = false;
  bool _ugoiraComplete = false;
  bool _ugoiraControlsVisible = false;
  bool _imageControlsVisible = false;
  bool _imageBusy = false;
  LocalHistoryEntry? _fullScreenEntry;
  Window? _fullScreenWindow;
  bool get _fullScreen => _fullScreenEntry != null;
  final _viewerKey = GlobalKey();
  int? _zoomedPageIndex;
  int? _imageDragPointer;
  bool _imagePageDragging = false;
  double _imageDragStartOffset = 0;
  double _imageDragDx = 0;
  double _imageDragVelocity = 0;
  Duration _imageDragLastTime = Duration.zero;

  int _pageIndex = 0;
  bool _originalQuality = true;
  final ScrollController _pagePreviewScrollController = ScrollController();
  final MenuController _imageContextMenuController = MenuController();
  bool _isBookmarked = false;
  bool _isLiked = false;
  bool _bookmarkBusy = false;
  bool _likeBusy = false;
  UserProfile? _authorProfile;
  bool _authorProfileLoading = false;
  bool _authorFollowBusy = false;
  String? _authorProfileError;
  String? _bookmarkId;
  int _bookmarkCount = 0;
  int _likeCount = 0;
  final PageController _pageController = PageController();

  int _frameIndex = 0;
  bool _playing = false;
  double _speed = 1;
  Timer? _frameTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  @override
  void dispose() {
    if (_fullScreen) _restoreSystemUi();
    _frameTimer?.cancel();
    _pageController.dispose();
    _pagePreviewScrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _frameTimer?.cancel();
    final controller = AppScope.read(context);
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _mediaError = null;
        _detail = null;
        _isBookmarked = false;
        _isLiked = false;
        _authorProfile = null;
        _authorProfileLoading = false;
        _authorFollowBusy = false;
        _authorProfileError = null;
        _bookmarkId = null;
        _bookmarkCount = 0;
        _likeCount = 0;
        _pages = const [];
        _cachedOriginalPageIndexes = <int>{};
        _cachedRegularPageIndexes = <int>{};
        _meta = null;
        _ugoira = null;
        _pageIndex = 0;
        _frameIndex = 0;
        _playing = false;
        _ugoiraLoading = false;
        _ugoiraError = null;
        _downloadProgress = null;
        _ugoiraFromCache = false;
        _ugoiraComplete = false;
        _ugoiraControlsVisible = false;
        _imageControlsVisible = false;
        _imageBusy = false;
        _zoomedPageIndex = null;
        _imageDragPointer = null;
        _imagePageDragging = false;
        _imageDragDx = 0;
        _imageDragVelocity = 0;
        _originalQuality = controller.defaultOriginalImage;
      });
    }
    try {
      final detail = await controller.api.fetchArtwork(widget.artworkId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _isBookmarked = detail.isBookmarked;
        _isLiked = detail.isLiked;
        _bookmarkId = detail.bookmarkId;
        _bookmarkCount = detail.artwork.bookmarkCount;
        _likeCount = detail.artwork.likeCount;
        _loading = false;
      });
      unawaited(controller.addRecent(detail.artwork));
      if (detail.artwork.authorId.isNotEmpty) {
        unawaited(_loadAuthorProfile(detail.artwork.authorId));
      }
      await _loadMedia(detail);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = errorMessage(error);
      });
    }
  }

  Future<void> _loadMedia(ArtworkDetail detail) async {
    if (_mediaLoading) return;
    setState(() {
      _mediaLoading = true;
      _mediaError = null;
      _ugoiraError = null;
      _imageControlsVisible = false;
      _zoomedPageIndex = null;
      _imageDragPointer = null;
      _imagePageDragging = false;
      _imageDragDx = 0;
      _imageDragVelocity = 0;
    });
    final api = AppScope.read(context).api;
    try {
      final futures = <Future<Object>>[
        api.fetchPages(detail.artwork.id),
        if (detail.artwork.isUgoira) api.fetchUgoiraMeta(detail.artwork.id),
      ];
      final results = await Future.wait<Object>(futures);
      if (!mounted) return;
      final pages = results[0] as List<ArtworkPageImage>;
      final meta = detail.artwork.isUgoira ? results[1] as UgoiraMeta : null;
      final cachedOriginalPageIndexes = <int>{};
      final cachedRegularPageIndexes = <int>{};
      final imageService = AppScope.read(context).imageService;
      if (AppScope.read(context).cache.enabled) {
        await Future.wait(
          pages.asMap().entries.map((entry) async {
            final page = entry.value;
            final original = page.original.trim();
            final regular = page.regular.trim();
            if (regular.isNotEmpty &&
                await imageService.hasCachedImage(regular)) {
              cachedRegularPageIndexes.add(entry.key);
            }
            if (!page.hasOriginal || original == regular) return;
            if (await imageService.hasCachedImage(original)) {
              cachedOriginalPageIndexes.add(entry.key);
            }
          }),
        );
      }
      if (!mounted) return;
      setState(() {
        _pages = pages;
        _cachedOriginalPageIndexes = cachedOriginalPageIndexes;
        _cachedRegularPageIndexes = cachedRegularPageIndexes;
        _meta = meta;
        _mediaLoading = false;
        _pageIndex = 0;
      });
      if (_pageController.hasClients) _pageController.jumpToPage(0);
      if (meta != null) unawaited(_loadUgoira(meta));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _mediaLoading = false;
        _mediaError = errorMessage(error);
      });
    }
  }

  Future<void> _loadUgoira(UgoiraMeta meta) async {
    if (_ugoiraLoading) return;
    _frameTimer?.cancel();
    setState(() {
      _ugoiraLoading = true;
      _ugoiraError = null;
      _downloadProgress = 0;
      _ugoira = null;
      _frameIndex = 0;
      _playing = false;
      _ugoiraFromCache = false;
      _ugoiraComplete = false;
      _ugoiraControlsVisible = false;
    });
    try {
      final controller = AppScope.read(context);
      final api = controller.api;
      final cache = controller.cache;
      var zipBytes = await cache.readUgoira(widget.artworkId, meta);
      var fromCache = zipBytes != null;
      final decoder = UgoiraStreamDecoder(
        artworkId: widget.artworkId,
        frames: meta.frames,
      );
      var playbackStarted = false;

      void publishStreamFrames() {
        if (!mounted || decoder.loadedFrameCount == 0) return;
        final partial = UgoiraPackage(
          artworkId: widget.artworkId,
          frames: decoder.frames,
          width: decoder.width,
          height: decoder.height,
        );
        final shouldPlay = !MediaQuery.disableAnimationsOf(context);
        if (!playbackStarted) {
          playbackStarted = true;
          setState(() {
            _ugoira = partial;
            _frameIndex = 0;
            _playing = shouldPlay;
          });
          if (shouldPlay) _scheduleFrame();
        } else {
          setState(() {
            _ugoira = partial;
            if (_frameIndex >= partial.frameCount) _frameIndex = 0;
          });
        }
      }

      void feedChunk(Uint8List chunk) {
        if (decoder.needsFallback) return;
        final before = decoder.loadedFrameCount;
        decoder.addChunk(chunk);
        if (decoder.loadedFrameCount > before) publishStreamFrames();
      }

      if (zipBytes != null) {
        // 本地缓存也分块喂给流式解析器，避免再等待后台 isolate 解码整包。
        for (var start = 0; start < zipBytes.length; start += 64 * 1024) {
          final end = start + 64 * 1024 < zipBytes.length
              ? start + 64 * 1024
              : zipBytes.length;
          feedChunk(Uint8List.sublistView(zipBytes, start, end));
        }
      } else {
        zipBytes = await api.downloadBytes(
          meta.zipUrl,
          maxBytes: 128 * 1024 * 1024,
          onProgress: (received, total) {
            if (!mounted) return;
            if (total != null && total > 0) {
              final progress = (received / total).clamp(0.0, 1.0);
              if (progress != _downloadProgress) {
                setState(() => _downloadProgress = progress);
              }
            }
          },
          onChunk: (chunk, received, total) {
            if (!mounted) return;
            feedChunk(chunk);
          },
        );
        await cache.writeUgoira(widget.artworkId, meta, zipBytes);
        fromCache = false;
      }
      UgoiraPackage package;
      if (decoder.isComplete) {
        package = decoder.toPackage();
      } else {
        // 少见结构（数据描述符、ZIP64 等）或帧缺失时由完整解码器校验。
        package = await compute(
          decodeUgoiraArchive,
          UgoiraArchiveRequest(
            artworkId: widget.artworkId,
            zipBytes: zipBytes,
            frames: meta.frames,
          ),
        );
      }
      if (!mounted) return;
      final shouldPlay = !MediaQuery.disableAnimationsOf(context);
      setState(() {
        _ugoira = package;
        _ugoiraLoading = false;
        _downloadProgress = null;
        _ugoiraFromCache = fromCache;
        _ugoiraComplete = true;
        if (_frameIndex >= package.frames.length) _frameIndex = 0;
        if (!playbackStarted) _playing = shouldPlay;
      });
      if (!playbackStarted && shouldPlay) _scheduleFrame();
    } catch (error) {
      if (!mounted) return;
      _frameTimer?.cancel();
      setState(() {
        _ugoiraLoading = false;
        _downloadProgress = null;
        _playing = false;
        _ugoiraComplete = false;
        _ugoira = null;
        _ugoiraError = error is UgoiraFormatException
            ? error.message
            : errorMessage(error);
      });
    }
  }

  void _scheduleFrame() {
    _frameTimer?.cancel();
    final package = _ugoira;
    if (!_playing || package == null || package.frames.isEmpty) return;
    final index = _frameIndex.clamp(0, package.frames.length - 1);
    final delay = (package.frames[index].delayMs / _speed).round().clamp(
      15,
      60000,
    );
    _frameTimer = Timer(Duration(milliseconds: delay), () {
      if (!mounted || !_playing || _ugoira == null) return;
      final current = _ugoira!;
      setState(() {
        _frameIndex = (_frameIndex + 1) % current.frames.length;
      });
      _scheduleFrame();
    });
  }

  void _togglePlay() {
    final package = _ugoira;
    if (package == null || package.frames.isEmpty) return;
    setState(() => _playing = !_playing);
    if (_playing) {
      _scheduleFrame();
    } else {
      _frameTimer?.cancel();
    }
  }

  void _toggleUgoiraControls() {
    if (_ugoira == null || _ugoiraError != null) return;
    setState(() => _ugoiraControlsVisible = !_ugoiraControlsVisible);
  }

  void _toggleImageControls() {
    if (_pages.isEmpty ||
        _detail?.artwork.isUgoira == true ||
        _mediaError != null) {
      return;
    }
    setState(() => _imageControlsVisible = !_imageControlsVisible);
  }

  void _toggleFullScreen() {
    if (_fullScreen) {
      _fullScreenEntry!.remove();
      return;
    }
    // 在同一路由中展开画面，系统返回键和鼠标侧键会先退出全屏。
    final entry = LocalHistoryEntry(
      onRemove: () {
        if (!mounted) return;
        _restoreSystemUi();
        setState(() {
          _fullScreenEntry = null;
          _zoomedPageIndex = null;
        });
      },
    );
    ModalRoute.of(context)!.addLocalHistoryEntry(entry);
    setState(() {
      _fullScreenEntry = entry;
      _zoomedPageIndex = null;
    });
    if (defaultTargetPlatform == TargetPlatform.windows) {
      try {
        final window = WindowManager.instance.getCurrent();
        if (window != null && !window.isFullScreen) {
          window.isFullScreen = true;
          _fullScreenWindow = window;
        }
      } catch (_) {
        // 原生窗口不可用时仍可在应用内铺满画面。
      }
    } else if (_isMobile) {
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
      );
    }
  }

  void _restoreSystemUi() {
    if (_fullScreenWindow != null) {
      try {
        _fullScreenWindow!.isFullScreen = false;
      } catch (_) {
        // 窗口可能已经关闭。
      }
      _fullScreenWindow = null;
    } else if (_isMobile) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
  }

  Future<({String url, Uint8List bytes})> _loadBestCurrentImage() async {
    if (_pages.isEmpty || _pageIndex < 0 || _pageIndex >= _pages.length) {
      throw Exception('当前没有可用的图片页面。');
    }
    final page = _pages[_pageIndex];
    final urls = <String>{
      page.original.trim(),
      page.regular.trim(),
    }.where((url) => url.isNotEmpty);
    Object? lastError;
    for (final url in urls) {
      try {
        return (
          url: url,
          bytes: await AppScope.read(context).imageService.load(url),
        );
      } catch (error) {
        lastError = error;
      }
    }
    if (lastError != null) throw lastError;
    throw Exception('当前没有可用的图片地址。');
  }

  bool _pageHasQualityChoice(int index) {
    if (index < 0 || index >= _pages.length) return false;
    final page = _pages[index];
    final original = page.original.trim();
    final regular = page.regular.trim();
    return original.isNotEmpty && regular.isNotEmpty && original != regular;
  }

  bool _useOriginalForPage(int index) {
    if (!_pageHasQualityChoice(index)) return _originalQuality;
    if (_cachedOriginalPageIndexes.contains(index)) return true;
    if (_cachedRegularPageIndexes.contains(index)) return false;
    return _originalQuality;
  }

  String _currentImageFileName(String extension) {
    final title = _detail?.artwork.displayTitle ?? 'pixiv';
    final base = safeArtworkFileName(title, widget.artworkId);
    return '${base}_p${_pageIndex + 1}.$extension';
  }

  Future<void> _copyCurrentImage() async {
    if (_imageBusy) return;
    setState(() => _imageBusy = true);
    try {
      final source = await _loadBestCurrentImage();
      if (!mounted) return;
      await AppScope.read(context).imageExporter.copy(
        source.bytes,
        fileName: _currentImageFileName(imageExtensionFromUrl(source.url)),
      );
      if (mounted) showTrToast(context, '图片已复制到剪贴板。');
    } catch (error) {
      if (mounted) showTrToast(context, '复制图片失败：${errorMessage(error)}');
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }

  Future<void> _saveCurrentImage() async {
    if (_imageBusy) return;
    setState(() => _imageBusy = true);
    try {
      final source = await _loadBestCurrentImage();
      if (!mounted) return;
      final extension = imageExtensionFromUrl(source.url);
      final path = await AppScope.read(context).imageExporter.save(
        source.bytes,
        fileName: _currentImageFileName(extension),
        extension: extension,
      );
      if (mounted && path != null) {
        showTrToast(context, '图片已保存：$path');
      }
    } catch (error) {
      if (mounted) showTrToast(context, '保存图片失败：${errorMessage(error)}');
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }

  Future<void> _shareCurrentImage() async {
    if (_imageBusy) return;
    setState(() => _imageBusy = true);
    try {
      final source = await _loadBestCurrentImage();
      if (!mounted) return;
      final fileName = _currentImageFileName(imageExtensionFromUrl(source.url));
      await AppScope.read(context).imageExporter.share(
        source.bytes,
        fileName: fileName,
        text: 'https://www.pixiv.net/artworks/${widget.artworkId}',
      );
    } catch (error) {
      if (mounted) showTrToast(context, '转发图片失败：${errorMessage(error)}');
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }

  void _showImageContextMenu(Offset localPosition) {
    if (_imageBusy ||
        _detail == null ||
        _detail!.artwork.isUgoira ||
        _pages.isEmpty ||
        _mediaError != null) {
      return;
    }
    _imageContextMenuController.open(position: localPosition);
  }

  Widget _imageContextMenuItem({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) => Padding(
    padding: const EdgeInsets.all(4),
    child: MenuItemButton(
      onPressed: onPressed,
      clipBehavior: Clip.antiAlias,
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        minimumSize: const WidgetStatePropertyAll(Size(184, 44)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      child: SizedBox(
        width: 184,
        child: TrRow(
          title: Row(
            spacing: 9,
            children: [
              TrIcon(icon, size: 16),
              TrText(label, autoContrast: false),
            ],
          ),
          minHeight: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          borderRadius: BorderRadius.circular(10),
          backgroundColor: Colors.transparent,
        ),
      ),
    ),
  );

  Widget _buildImageContextMenu() {
    final ui = context.ui;
    return MenuAnchor(
      controller: _imageContextMenuController,
      consumeOutsideTap: true,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(ui.canvas),
        shadowColor: const WidgetStatePropertyAll(Colors.black26),
        elevation: const WidgetStatePropertyAll(4),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            side: BorderSide(color: ui.line),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      menuChildren: [
        if (!_isMobile)
          _imageContextMenuItem(
            icon: LucideIcons.copy,
            label: '复制图片',
            onPressed: _copyCurrentImage,
          ),
        _imageContextMenuItem(
          icon: LucideIcons.download,
          label: '保存图片…',
          onPressed: _saveCurrentImage,
        ),
        _imageContextMenuItem(
          icon: LucideIcons.share2,
          label: '转发图片…',
          onPressed: _shareCurrentImage,
        ),
      ],
      child: const SizedBox.expand(),
    );
  }

  void _onPageZoomChanged(int index, bool zoomed) {
    if (zoomed) {
      _cancelImagePageDrag();
      if (_zoomedPageIndex != index) {
        setState(() => _zoomedPageIndex = index);
      }
    } else if (_zoomedPageIndex == index) {
      setState(() => _zoomedPageIndex = null);
    }
  }

  void _cancelImagePageDrag() {
    final wasDragging = _imagePageDragging;
    _imageDragPointer = null;
    _imagePageDragging = false;
    _imageDragDx = 0;
    _imageDragVelocity = 0;
    if (wasDragging && _pageController.hasClients && _pages.length > 1) {
      final target = (_pageController.page ?? _pageIndex.toDouble())
          .round()
          .clamp(0, _pages.length - 1);
      _pageController.animateToPage(
        target,
        duration: context.feedbackTime,
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onImagePointerDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons & kPrimaryMouseButton == 0) {
      return;
    }
    if (_imageDragPointer != null) {
      // 第二根手指按下：这是缩放手势，交给 InteractiveViewer。
      _cancelImagePageDrag();
      return;
    }
    if (_zoomedPageIndex != null || _pages.length < 2 || _mediaError != null) {
      return;
    }
    _imageDragPointer = event.pointer;
    _imageDragStartOffset = _pageController.hasClients
        ? _pageController.position.pixels
        : 0;
    _imageDragDx = 0;
    _imageDragVelocity = 0;
    _imageDragLastTime = event.timeStamp;
    _imagePageDragging = false;
  }

  void _onImagePointerMove(PointerMoveEvent event) {
    if (event.pointer != _imageDragPointer) return;
    _imageDragDx += event.delta.dx;
    final elapsed = event.timeStamp - _imageDragLastTime;
    if (elapsed.inMicroseconds > 0) {
      _imageDragVelocity =
          event.delta.dx /
          (elapsed.inMicroseconds / Duration.microsecondsPerSecond);
    }
    _imageDragLastTime = event.timeStamp;
    if (!_imagePageDragging && _imageDragDx.abs() > 10) {
      _imagePageDragging = true;
    }
    if (!_imagePageDragging || !_pageController.hasClients) return;
    final position = _pageController.position;
    final next = (_imageDragStartOffset - _imageDragDx)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    _pageController.jumpTo(next);
  }

  void _onImagePointerUp(PointerUpEvent event) {
    if (event.pointer != _imageDragPointer) return;
    final wasDragging = _imagePageDragging;
    _imageDragPointer = null;
    _imagePageDragging = false;
    if (!wasDragging || !_pageController.hasClients) {
      _imageDragDx = 0;
      _imageDragVelocity = 0;
      return;
    }
    final page = _pageController.page ?? _pageIndex.toDouble();
    var target = page.round();
    if (_imageDragVelocity.abs() > 500) {
      target = _imageDragVelocity < 0 ? page.ceil() : page.floor();
    }
    target = target.clamp(0, _pages.length - 1);
    _imageDragDx = 0;
    _imageDragVelocity = 0;
    _pageController.animateToPage(
      target,
      duration: context.feedbackTime,
      curve: Curves.easeOutCubic,
    );
  }

  void _onImagePointerCancel(PointerCancelEvent event) {
    if (event.pointer == _imageDragPointer) _cancelImagePageDrag();
  }

  void _onPagePreviewPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.scrollDelta.dy.abs() <= event.scrollDelta.dx.abs() ||
        !_pagePreviewScrollController.hasClients) {
      return;
    }
    final position = _pagePreviewScrollController.position;
    final target = (position.pixels + event.scrollDelta.dy)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if (target != position.pixels) {
      _pagePreviewScrollController.jumpTo(target);
    }
  }

  void _cycleSpeed() {
    setState(() {
      _speed = switch (_speed) {
        0.5 => 1.0,
        1.0 => 2.0,
        _ => 0.5,
      };
    });
    if (_playing) _scheduleFrame();
  }

  String get _speedLabel => switch (_speed) {
    0.5 => '0.5×',
    1.0 => '1×',
    _ => '2×',
  };

  Future<void> _openExport() async {
    final detail = _detail;
    final package = _ugoira;
    if (!_ugoiraComplete || detail == null || package == null) return;
    final wasPlaying = _playing;
    _frameTimer?.cancel();
    if (_playing) setState(() => _playing = false);
    await showUgoiraExportSheet(
      context,
      artwork: detail.artwork,
      package: package,
      exporter: AppScope.read(context).exporter,
    );
    if (mounted && wasPlaying && _ugoira != null) {
      setState(() => _playing = true);
      _scheduleFrame();
    }
  }

  Future<void> _openTagSearch(String tag) async {
    final wasPlaying = _playing;
    if (_playing) {
      _frameTimer?.cancel();
      setState(() => _playing = false);
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          appBar: TrAppBar(
            '标签：$tag',
            leading: TrToolButton(
              LucideIcons.arrowLeft,
              '返回',
              () => Navigator.of(ctx).pop(),
            ),
          ),
          body: SafeArea(child: SearchPage(initialQuery: tag)),
        ),
      ),
    );
    if (mounted && wasPlaying && _ugoira != null) {
      setState(() => _playing = true);
      _scheduleFrame();
    }
  }

  Future<void> _loadAuthorProfile(String authorId) async {
    if (authorId.isEmpty) return;
    if (mounted) {
      setState(() {
        _authorProfileLoading = true;
        _authorProfileError = null;
      });
    }
    try {
      final profile = await AppScope.read(context).api
          .fetchUserProfile(authorId);
      if (!mounted || _detail?.artwork.authorId != authorId) return;
      setState(() {
        _authorProfile = profile;
        _authorProfileLoading = false;
        _authorProfileError = null;
      });
    } catch (error) {
      if (!mounted || _detail?.artwork.authorId != authorId) return;
      setState(() {
        _authorProfileLoading = false;
        _authorProfileError = errorMessage(error);
      });
    }
  }

  Future<void> _openPixiv() async {
    try {
      final ok = await launchUrl(
        Uri.parse('https://www.pixiv.net/artworks/${widget.artworkId}'),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) showTrToast(context, '无法打开系统浏览器。');
    } catch (_) {
      if (mounted) showTrToast(context, '无法打开系统浏览器。');
    }
  }

  Future<void> _toggleAuthorFollow(String authorId) async {
    if (_authorFollowBusy || authorId.isEmpty) return;
    final controller = AppScope.read(context);
    var profile = _authorProfile;
    if (profile == null) {
      await _loadAuthorProfile(authorId);
      profile = _authorProfile;
      if (!mounted) return;
      if (profile == null) {
        showTrToast(context, _authorProfileError ?? '暂时无法读取画师关注状态。');
        return;
      }
    }

    if (!controller.signedIn) {
      final loggedIn = await showPixivLoginDialog(context);
      if (!loggedIn || !mounted) return;
      await _loadAuthorProfile(authorId);
      if (mounted) showTrToast(context, '已登录 pixiv，请再点一次关注。');
      return;
    }

    if (profile.isBlocking) {
      showTrToast(context, '已屏蔽该画师，无法关注。');
      return;
    }
    if (profile.isFollowed) {
      final confirmed = await showTrConfirm(
        context,
        '取消关注 ${profile.displayName}？',
        '取消关注后，这位画师的新作将不再出现在你的关注页。',
        '取消关注',
      );
      if (!confirmed || !mounted) return;
    }

    setState(() => _authorFollowBusy = true);
    try {
      if (profile.isFollowed) {
        await controller.unfollowUser(authorId);
      } else {
        await controller.followUser(authorId);
      }
      if (!mounted) return;
      final isFollowed = !profile.isFollowed;
      setState(() {
        _authorProfile = profile!.copyWith(isFollowed: isFollowed);
      });
      showTrToast(
        context,
        isFollowed
            ? '已关注 ${profile.displayName}。'
            : '已取消关注 ${profile.displayName}。',
      );
    } catch (error) {
      if (mounted) showTrToast(context, errorMessage(error));
    } finally {
      if (mounted) setState(() => _authorFollowBusy = false);
    }
  }

  Future<bool> _ensureArtworkActionLogin() async {
    final controller = AppScope.read(context);
    if (controller.signedIn) return true;
    final loggedIn = await showPixivLoginDialog(context);
    if (!loggedIn || !mounted) return false;
    try {
      final detail = await controller.api.fetchArtwork(widget.artworkId);
      if (!mounted) return false;
      setState(() {
        _detail = detail;
        _isBookmarked = detail.isBookmarked;
        _isLiked = detail.isLiked;
        _bookmarkId = detail.bookmarkId;
        _bookmarkCount = detail.artwork.bookmarkCount;
        _likeCount = detail.artwork.likeCount;
      });
      return true;
    } catch (error) {
      if (mounted) showTrToast(context, errorMessage(error));
      return false;
    }
  }

  Future<void> _toggleBookmark() async {
    if (_bookmarkBusy || !await _ensureArtworkActionLogin() || !mounted) return;
    final controller = AppScope.read(context);
    final wasBookmarked = _isBookmarked;
    setState(() => _bookmarkBusy = true);
    try {
      if (wasBookmarked && (_bookmarkId == null || _bookmarkId!.isEmpty)) {
        try {
          final refreshed = await controller.api.fetchArtwork(widget.artworkId);
          if (refreshed.bookmarkId != null && mounted) {
            setState(() => _bookmarkId = refreshed.bookmarkId);
          }
        } catch (_) {
          // 保留当前状态，让 API 继续尝试按作品 ID 取消收藏。
        }
      }
      await controller.api.setArtworkBookmark(
        widget.artworkId,
        bookmarked: !wasBookmarked,
        bookmarkId: _bookmarkId,
      );
      ArtworkDetail? refreshed;
      if (!wasBookmarked) {
        try {
          refreshed = await controller.api.fetchArtwork(widget.artworkId);
        } catch (_) {
          // 收藏请求已成功，重新读取收藏编号失败时仍确认当前状态。
        }
      }
      if (!mounted) return;
      setState(() {
        _isBookmarked = !wasBookmarked;
        _bookmarkId =
            refreshed?.bookmarkId ?? (wasBookmarked ? null : _bookmarkId);
        _bookmarkCount = (_bookmarkCount + (wasBookmarked ? -1 : 1)).clamp(
          0,
          0x7fffffff,
        );
      });
      showTrToast(context, wasBookmarked ? '已取消收藏。' : '已收藏作品。');
    } catch (error) {
      if (mounted) showTrToast(context, errorMessage(error));
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
  }

  Future<void> _toggleLike() async {
    if (_likeBusy || !await _ensureArtworkActionLogin() || !mounted) return;
    final wasLiked = _isLiked;
    setState(() => _likeBusy = true);
    try {
      await AppScope.read(context).api
          .setArtworkLike(widget.artworkId, liked: !wasLiked);
      if (!mounted) return;
      setState(() {
        _isLiked = !wasLiked;
        _likeCount = (_likeCount + (wasLiked ? -1 : 1)).clamp(0, 0x7fffffff);
      });
      showTrToast(context, wasLiked ? '已取消喜欢。' : '已点赞。');
    } catch (error) {
      var recovered = false;
      try {
        final refreshed = await AppScope.read(context).api
            .fetchArtwork(widget.artworkId);
        if (refreshed.isLiked != wasLiked && mounted) {
          setState(() {
            _isLiked = refreshed.isLiked;
            _likeCount = refreshed.artwork.likeCount;
          });
          showTrToast(context, refreshed.isLiked ? '已点赞。' : '已取消喜欢。');
          recovered = true;
        }
      } catch (_) {
        // 保留原操作错误提示。
      }
      if (mounted && !recovered) showTrToast(context, errorMessage(error));
    } finally {
      if (mounted) setState(() => _likeBusy = false);
    }
  }

  void _goToPage(int index) {
    if (index < 0 || index >= _pages.length) return;
    _pageController.animateToPage(
      index,
      duration: context.feedbackTime,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_fullScreen) {
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape):
              _fullScreenEntry!.remove,
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            key: const ValueKey('artwork-fullscreen'),
            backgroundColor: _viewerBackground,
            body: SafeArea(child: _buildViewer(context)),
          ),
        ),
      );
    }
    final ui = context.ui;
    final detail = _detail;
    final title =
        detail?.artwork.displayTitle ?? widget.preview?.displayTitle ?? '作品详情';
    final isWindows = defaultTargetPlatform == TargetPlatform.windows;
    final page = Scaffold(
      backgroundColor: ui.canvas,
      appBar: isWindows
          ? null
          : TrAppBar(
              title,
              leading: TrToolButton(
                LucideIcons.arrowLeft,
                '返回',
                () => Navigator.of(context).pop(),
              ),
            ),
      body: _error != null && detail == null
          ? TrEmptyView(
              '无法打开这个作品',
              hint: _error,
              icon: LucideIcons.circleAlert,
              action: TrButton(
                '重试',
                icon: LucideIcons.refreshCw,
                onPressed: _load,
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 1040;
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _buildViewer(context)),
                      Container(
                        width: 390,
                        decoration: BoxDecoration(
                          color: ui.canvas,
                          border: Border(left: BorderSide(color: ui.line)),
                        ),
                        child: _buildInfoPanel(context, scrollable: true),
                      ),
                    ],
                  );
                }
                final viewerHeight = (constraints.maxWidth * 1.04).clamp(
                  330.0,
                  620.0,
                );
                return CustomScrollView(
                  key: const PageStorageKey('artwork-detail'),
                  slivers: [
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: viewerHeight,
                        child: _buildViewer(context),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: _buildInfoPanel(context, scrollable: false),
                    ),
                  ],
                );
              },
            ),
    );
    if (!isWindows) return page;
    return AppWindowChrome(
      section: title,
      onBack: () => Navigator.of(context).pop(),
      child: page,
    );
  }

  Widget _buildViewer(BuildContext context) => ColoredBox(
    key: _viewerKey,
    color: _viewerBackground,
    child: Stack(fit: StackFit.expand, children: [_buildStage(context)]),
  );

  Widget _buildStage(BuildContext context) {
    final detail = _detail;
    if (_loading || detail == null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          if (widget.preview?.thumbnailUrl.isNotEmpty ?? false)
            Hero(
              tag: widget.preview!,
              child: Opacity(
                opacity: 0.45,
                child: PixivNetworkImage(
                  widget.preview!.thumbnailUrl,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          const Center(child: TrBusy(size: 22)),
        ],
      );
    }
    if (_mediaLoading) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Hero(
            tag: widget.preview ?? detail.artwork,
            child: Opacity(
              opacity: 0.5,
              child: PixivNetworkImage(
                detail.regularUrl,
                placeholderUrl: widget.preview?.thumbnailUrl,
                fit: BoxFit.contain,
              ),
            ),
          ),
          const Center(child: TrBusy(size: 22)),
        ],
      );
    }
    if (_mediaError != null) {
      return _ViewerMessage(
        icon: LucideIcons.circleAlert,
        title: '画作页面加载失败',
        detail: _mediaError!,
        action: TrButton(
          '重试',
          icon: LucideIcons.refreshCw,
          onPressed: () => _loadMedia(detail),
        ),
      );
    }
    if (detail.artwork.isUgoira) return _buildUgoiraStage(context, detail);
    if (_pages.isEmpty) {
      return _ViewerMessage(
        icon: LucideIcons.imageOff,
        title: '这个作品没有可显示的页面',
        detail: '可以到 pixiv 查看作品原页。',
        action: TrButton(
          '重试',
          icon: LucideIcons.refreshCw,
          onPressed: () => _loadMedia(detail),
        ),
      );
    }

    final previewThumbnail = widget.preview?.thumbnailUrl.trim() ?? '';
    final firstPageThumbnail = previewThumbnail.isNotEmpty
        ? previewThumbnail
        : detail.regularUrl;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '画作画面，轻点显示或隐藏图片控件',
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 菜单锚点和手势层铺满同一个 Stack，共用画面内的局部坐标。
          _buildImageContextMenu(),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleImageControls,
            onSecondaryTapDown: (details) =>
                _showImageContextMenu(details.localPosition),
            onLongPressStart: (details) =>
                _showImageContextMenu(details.localPosition),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onImagePointerDown,
              onPointerMove: _onImagePointerMove,
              onPointerUp: _onImagePointerUp,
              onPointerCancel: _onImagePointerCancel,
              child: PageView.builder(
                key: const PageStorageKey('artwork-pages'),
                controller: _pageController,
                itemCount: _pages.length,
                allowImplicitScrolling: true,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (index) => setState(() {
                  _pageIndex = index;
                  _zoomedPageIndex = null;
                }),
                itemBuilder: (context, index) {
                  final page = _pages[index];
                  final original = _useOriginalForPage(index);
                  return _ZoomableMedia(
                    key: ValueKey(
                      'page-$index-${original ? 'original' : 'regular'}',
                    ),
                    active: index == _pageIndex,
                    fullScreen: _fullScreen,
                    onZoomChanged: (zoomed) =>
                        _onPageZoomChanged(index, zoomed),
                    child: _ProgressiveArtworkImage(
                      primaryUrl: original ? page.original : page.regular,
                      placeholderUrl: page.regular.isNotEmpty
                          ? page.regular
                          : index == 0
                          ? detail.regularUrl
                          : '',
                      thumbnailUrl: index == 0 ? firstPageThumbnail : '',
                      pageIndex: index,
                    ),
                  );
                },
              ),
            ),
          ),
          if (_imageControlsVisible) ...[
            Positioned(
              top: 12,
              right: 12,
              child: _DarkPill(
                key: const ValueKey('image-actions'),
                child: _imageBusy
                    ? const Padding(
                        padding: EdgeInsets.all(8),
                        child: TrBusy(size: 16),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _DarkIconButton(
                            icon: LucideIcons.share2,
                            tooltip: '转发图片…',
                            onTap: _shareCurrentImage,
                          ),
                          if (!_isMobile)
                            _DarkIconButton(
                              icon: LucideIcons.copy,
                              tooltip: '复制图片',
                              onTap: _copyCurrentImage,
                            ),
                          _DarkIconButton(
                            icon: LucideIcons.download,
                            tooltip: '保存图片…',
                            onTap: _saveCurrentImage,
                          ),
                        ],
                      ),
              ),
            ),
            _buildViewerControls(
              leading:
                  _pageHasQualityChoice(_pageIndex) &&
                      !_cachedOriginalPageIndexes.contains(_pageIndex)
                  ? _DarkPill(
                      key: const ValueKey('image-controls'),
                      child: _DarkIconButton(
                        icon: _originalQuality
                            ? LucideIcons.scan
                            : LucideIcons.image,
                        tooltip: _originalQuality
                            ? '当前为原图，点击切换为 1200px 标准图'
                            : '当前为标准图，点击加载原图',
                        onTap: () => setState(() {
                          _originalQuality = !_originalQuality;
                          _zoomedPageIndex = null;
                        }),
                        trailingLabel: _originalQuality ? '原图' : '标准',
                      ),
                    )
                  : null,
              center: _pages.length > 1
                  ? _DarkPill(
                      key: const ValueKey('image-page-controls'),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _DarkIconButton(
                            icon: LucideIcons.chevronLeft,
                            tooltip: '上一页',
                            onTap: _pageIndex > 0
                                ? () => _goToPage(_pageIndex - 1)
                                : null,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: TrText(
                              '${_pageIndex + 1} / ${_pages.length}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          _DarkIconButton(
                            icon: LucideIcons.chevronRight,
                            tooltip: '下一页',
                            onTap: _pageIndex < _pages.length - 1
                                ? () => _goToPage(_pageIndex + 1)
                                : null,
                          ),
                        ],
                      ),
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildViewerControls({Widget? leading, Widget? center}) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0x94000000)],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 42, 14, 14),
            child: Row(
              spacing: 8,
              children: [
                ?leading,
                Expanded(
                  child: Center(
                    child: FittedBox(fit: BoxFit.scaleDown, child: center),
                  ),
                ),
                Material(
                  color: _darkPillColor,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: TrToolButton(
                    key: const ValueKey('artwork-fullscreen-toggle'),
                    _fullScreen ? LucideIcons.minimize : LucideIcons.maximize,
                    _fullScreen ? '退出全屏' : '全屏预览',
                    _toggleFullScreen,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUgoiraStage(BuildContext context, ArtworkDetail detail) {
    final meta = _meta;
    final package = _ugoira;
    final previewUrl = meta?.previewUrl.isNotEmpty == true
        ? meta!.previewUrl
        : detail.regularUrl;

    if (_ugoiraLoading && package == null) {
      final progress = _downloadProgress;
      return Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: 0.38,
            child: PixivNetworkImage(previewUrl, fit: BoxFit.contain),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 42),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const TrBusy(size: 22),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: 230,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        color: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (_ugoiraError != null || package == null || meta == null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: 0.32,
            child: PixivNetworkImage(previewUrl, fit: BoxFit.contain),
          ),
          _ViewerMessage(
            icon: LucideIcons.circleAlert,
            title: '动图加载失败',
            detail: _ugoiraError ?? '没有读取到动图帧。',
            action: TrButton(
              '重新加载动图',
              icon: LucideIcons.refreshCw,
              onPressed: meta == null ? null : () => _loadUgoira(meta),
            ),
          ),
        ],
      );
    }

    final frame =
        package.frames[_frameIndex.clamp(0, package.frames.length - 1)];
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '动图画面，轻点显示或隐藏播放控件',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleUgoiraControls,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _ZoomableMedia(
              fullScreen: _fullScreen,
              child: Center(
                child: Image.memory(
                  key: const ValueKey('ugoira-frame'),
                  frame.bytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                  semanticLabel: 'Ugoira 第 ${_frameIndex + 1} 帧',
                  errorBuilder: (_, _, _) => const _ViewerMessage(
                    icon: LucideIcons.imageOff,
                    title: '无法显示这一帧',
                    detail: '请重试加载动图。',
                  ),
                ),
              ),
            ),
            if (_ugoiraControlsVisible)
              _buildViewerControls(
                center: _DarkPill(
                  key: const ValueKey('ugoira-controls'),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _DarkIconButton(
                        icon: _playing ? LucideIcons.pause : LucideIcons.play,
                        tooltip: _playing ? '暂停动图' : '播放动图',
                        onTap: _togglePlay,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: TrText(
                          '${_frameIndex + 1} / ${package.frameCount}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Container(
                        width: 1,
                        height: 16,
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                      const SizedBox(width: 4),
                      _DarkIconButton(
                        tooltip: '切换播放速度',
                        onTap: _cycleSpeed,
                        trailingLabel: _speedLabel,
                      ),
                      _DarkIconButton(
                        icon: LucideIcons.download,
                        tooltip: '导出或转发此动图',
                        onTap: _ugoiraComplete ? _openExport : null,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPagePreviewStrip(BuildContext context) {
    final ui = context.ui;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TrText(
                '多图预览',
                style: TextStyle(
                  color: ui.ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (_pages.isNotEmpty)
              TrText('${_pageIndex + 1} / ${_pages.length}', style: ui.caption),
          ],
        ),
        const SizedBox(height: 9),
        if (_pages.isEmpty)
          const TrSkeleton(height: 82)
        else
          Listener(
            key: const PageStorageKey('artwork-thumbnails'),
            onPointerSignal: _onPagePreviewPointerSignal,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  ...ScrollConfiguration.of(context).dragDevices,
                  PointerDeviceKind.mouse,
                },
              ),
              child: SizedBox(
                height: 82,
                child: ListView.separated(
                  key: const ValueKey('artwork-page-previews'),
                  controller: _pagePreviewScrollController,
                  scrollDirection: Axis.horizontal,
                  itemCount: _pages.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final page = _pages[index];
                    final selected = index == _pageIndex;
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: '第 ${index + 1} 页预览',
                      child: GestureDetector(
                        key: ValueKey('artwork-page-preview-$index'),
                        onTap: () => _goToPage(index),
                        child: AnimatedContainer(
                          duration: context.feedbackTime,
                          width: 62,
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: selected ? context.accent : ui.soft,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected ? context.accent : ui.line,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(7),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                PixivNetworkImage(
                                  page.thumbnail,
                                  fit: BoxFit.cover,
                                ),
                                Align(
                                  alignment: Alignment.bottomRight,
                                  child: Container(
                                    margin: const EdgeInsets.all(3),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.68,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: TrText(
                                      '${index + 1}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAuthorFollowButton(String authorId) {
    if (_authorProfileLoading) {
      return const SizedBox(
        width: 74,
        height: 36,
        child: Center(child: TrBusy(size: 16)),
      );
    }
    final profile = _authorProfile;
    if (profile == null) {
      return TrButton(
        '重试',
        style: TrButtonStyle.secondary,
        icon: LucideIcons.refreshCw,
        loading: _authorFollowBusy,
        onPressed: _authorFollowBusy
            ? null
            : () => _loadAuthorProfile(authorId),
      );
    }
    final signedIn = AppScope.read(context).signedIn;
    final isFollowed = profile.isFollowed;
    return TrButton(
      !signedIn
          ? '登录后关注'
          : isFollowed
          ? '已关注'
          : '关注',
      style: isFollowed ? TrButtonStyle.secondary : TrButtonStyle.primary,
      icon: !signedIn
          ? LucideIcons.logIn
          : isFollowed
          ? LucideIcons.userCheck
          : LucideIcons.userPlus,
      loading: _authorFollowBusy,
      onPressed: _authorFollowBusy || profile.isBlocking
          ? null
          : () => _toggleAuthorFollow(authorId),
    );
  }

  Widget _buildAuthorRow(BuildContext context, Artwork artwork) {
    final ui = context.ui;
    final preview = widget.preview;
    final source = preview ?? artwork;
    final sameAuthor = preview?.authorId == artwork.authorId;
    final avatarUrl = [
      _authorProfile?.avatarUrl,
      artwork.authorAvatarUrl,
      if (sameAuthor) preview?.authorAvatarUrl,
    ].whereType<String>().where((url) => url.isNotEmpty).firstOrNull;
    final name =
        [
          artwork.authorName,
          _authorProfile?.name,
          if (sameAuthor) preview?.authorName,
        ].whereType<String>().where((name) => name.isNotEmpty).firstOrNull ??
        '未知画师';
    final author = TrRow(
      key: const ValueKey('artwork-author-link'),
      backgroundColor: Colors.transparent,
      onTap: artwork.authorId.isEmpty
          ? null
          : () => openAuthorPage(
              context,
              authorId: artwork.authorId,
              authorName: name,
              authorAvatarUrl: avatarUrl,
            ),
      leading: ArtworkHero.avatar(
        source,
        child: TrAvatar(
          name,
          size: 42,
          image: avatarUrl == null
              ? null
              : PixivCacheImage(
                  avatarUrl,
                  imageService: AppScope.read(context).imageService,
                ),
        ),
      ),
      title: ArtworkHero.name(
        source,
        child: TrText(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: ui.ink,
          ),
        ),
      ),
      subtitle: TrText(
        [
          if (artwork.createDate != null) formatDate(artwork.createDate),
          'pixiv #${artwork.id}',
        ].join(' · '),
        style: ui.caption,
      ),
      trailing: artwork.authorId.isEmpty
          ? null
          : const TrIcon(LucideIcons.chevronRight),
    );
    if (artwork.authorId.isEmpty) return author;
    final follow = _detail == null
        ? const TrSkeleton(width: 74, height: 36)
        : _buildAuthorFollowButton(artwork.authorId);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 320 ||
            MediaQuery.textScalerOf(context).scale(15) > 18) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [author, const SizedBox(height: 8), follow],
          );
        }
        return Row(
          children: [
            Expanded(child: author),
            const SizedBox(width: 8),
            follow,
          ],
        );
      },
    );
  }

  Widget _buildInfoPanel(BuildContext context, {required bool scrollable}) {
    final ui = context.ui;
    final detail = _detail;
    final preview = detail?.artwork ?? widget.preview;
    final Widget content;
    if (detail == null) {
      content = _InfoSkeleton(showHeader: preview == null);
    } else {
      final artwork = detail.artwork;
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (detail.seriesTitle != null) ...[
            const SizedBox(height: 6),
            TrText('系列 · ${detail.seriesTitle}', style: ui.caption),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TrButton(
                  key: const ValueKey('artwork-like-button'),
                  _isLiked ? '已喜欢 $_likeCount' : '喜欢 $_likeCount',
                  style: _isLiked
                      ? TrButtonStyle.secondary
                      : TrButtonStyle.primary,
                  icon: _isLiked ? Icons.favorite : Icons.favorite_border,
                  loading: _likeBusy,
                  onPressed: _likeBusy ? null : _toggleLike,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TrButton(
                  key: const ValueKey('artwork-bookmark-button'),
                  _isBookmarked ? '已收藏 $_bookmarkCount' : '收藏 $_bookmarkCount',
                  style: _isBookmarked
                      ? TrButtonStyle.secondary
                      : TrButtonStyle.primary,
                  icon: _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                  loading: _bookmarkBusy,
                  onPressed: _bookmarkBusy ? null : _toggleBookmark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  icon: LucideIcons.eye,
                  value: formatCount(artwork.viewCount),
                  label: '浏览',
                ),
              ),
              Expanded(
                child: _Metric(
                  icon: LucideIcons.bookmark,
                  value: formatCount(_bookmarkCount),
                  label: '收藏',
                ),
              ),
              Expanded(
                child: _Metric(
                  icon: LucideIcons.heart,
                  value: formatCount(_likeCount),
                  label: '喜欢',
                ),
              ),
              Expanded(
                child: _Metric(
                  icon: LucideIcons.messageCircle,
                  value: formatCount(artwork.commentCount),
                  label: '评论',
                ),
              ),
            ],
          ),
          if (artwork.isUgoira) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: ui.soft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    LucideIcons.clapperboard,
                    size: 18,
                    color: context.accent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TrText(
                          'Ugoira 动图',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: ui.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        if (_ugoira == null)
                          if (_ugoiraLoading)
                            const TrBusy(size: 14)
                          else
                            TrText(
                              '载入失败时可重试',
                              style: ui.caption.copyWith(height: 1.5),
                            )
                        else if (_ugoiraComplete)
                          TrText(
                            '${_ugoira!.frameCount} 帧 · '
                            '${formatDuration(_ugoira!.totalDurationMs)} · '
                            '${_ugoira!.width}×${_ugoira!.height}',
                            style: ui.caption.copyWith(height: 1.5),
                          )
                        else
                          TrText(
                            '${_ugoira!.frameCount}/${_meta?.frames.length ?? _ugoira!.frameCount} 帧',
                            style: ui.caption.copyWith(height: 1.5),
                          ),
                        if (_ugoira != null && _ugoiraComplete) ...[
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Icon(
                                LucideIcons.circleCheck,
                                size: 13,
                                color: ui.success,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: TrText(
                                  _ugoiraFromCache
                                      ? '来自本地缓存，无需重新下载'
                                      : '已缓存到本地，再次打开无需下载',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                  background: ui.soft,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 13),
            TrButton(
              '导出 / 转发动图',
              icon: LucideIcons.share2,
              onPressed: _ugoira == null || !_ugoiraComplete
                  ? null
                  : _openExport,
            ),
            const SizedBox(height: 7),
            if (_ugoiraComplete)
              TrText(
                '可复制内存中的动态 WebP 直接转发，也可保存 GIF / WebP 到本地。',
                style: ui.caption.copyWith(height: 1.5),
              ),
          ],
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 16),
          TrText(
            '标签',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: ui.ink,
            ),
          ),
          const SizedBox(height: 9),
          if (detail.tags.isEmpty)
            TrText('这个作品没有标签。', style: ui.caption)
          else
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final tag in detail.tags)
                  TagPill(
                    label: tag.name,
                    trailingLabel:
                        tag.translation != null &&
                            tag.translation != tag.name &&
                            tag.translation!.isNotEmpty
                        ? tag.translation
                        : null,
                    dense: true,
                    tooltip: '在 pixiv 搜索标签：${tag.name}',
                    onTap: () => _openTagSearch(tag.name),
                  ),
              ],
            ),
          if (detail.caption.trim().isNotEmpty) ...[
            const SizedBox(height: 22),
            TrText(
              '作品简介',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: ui.ink,
              ),
            ),
            const SizedBox(height: 8),
            _ExpandableCaption(text: detail.caption.trim()),
          ],
          const SizedBox(height: 22),
          const Divider(),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TrLink(
              '在 pixiv 查看原页',
              icon: LucideIcons.externalLink,
              onTap: _openPixiv,
            ),
          ),
          const SizedBox(height: 4),
          TrText(
            '作品与角色版权归原作者及权利方所有，请尊重创作者的发布规则。',
            style: ui.caption.copyWith(height: 1.5),
          ),
        ],
      );
    }

    // 第一帧就用卡片数据提供 Hero 终点，加载完成后只更新内容。
    final panel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (preview != null) ...[
          if (!preview.isUgoira &&
              (_pages.length > 1 ||
                  ((_loading || _mediaLoading) && preview.pageCount > 1))) ...[
            _buildPagePreviewStrip(context),
            const SizedBox(height: 20),
          ],
          _buildAuthorRow(context, preview),
          const SizedBox(height: 18),
          ArtworkHero.title(
            widget.preview ?? preview,
            child: TrText(
              preview.displayTitle,
              style: TextStyle(
                color: ui.ink,
                fontSize: 22,
                fontWeight: FontWeight.w600,
                height: 1.35,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ],
        content,
      ],
    );
    if (scrollable) {
      return SingleChildScrollView(
        key: const PageStorageKey('artwork-info'),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
        child: panel,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 32),
      child: panel,
    );
  }
}

class _ZoomableMedia extends StatefulWidget {
  const _ZoomableMedia({
    super.key,
    required this.child,
    required this.fullScreen,
    this.active = true,
    this.onZoomChanged,
  });

  final Widget child;
  final bool fullScreen;
  final bool active;
  final ValueChanged<bool>? onZoomChanged;

  @override
  State<_ZoomableMedia> createState() => _ZoomableMediaState();
}

class _ZoomableMediaState extends State<_ZoomableMedia> {
  Offset _doubleTapPosition = Offset.zero;
  final TransformationController _transform = TransformationController();
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_handleTransformChanged);
  }

  @override
  void didUpdateWidget(covariant _ZoomableMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fullScreen != widget.fullScreen ||
        (oldWidget.active && !widget.active)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _resetZoom();
      });
    }
  }

  void _handleTransformChanged() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
    widget.onZoomChanged?.call(zoomed);
  }

  void _resetZoom() {
    if (_transform.value.getMaxScaleOnAxis() <= 1.001) return;
    _transform.value = Matrix4.identity();
  }

  void _consumePreviewMouseWheel(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {});
    }
  }

  @override
  void dispose() {
    _transform.removeListener(_handleTransformChanged);
    _transform.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_zoomed) {
      _resetZoom();
      return;
    }
    // 放大两倍，保持双击位置下的像素不动。
    _transform.value = Matrix4.identity()
      ..translateByDouble(-_doubleTapPosition.dx, -_doubleTapPosition.dy, 0, 1)
      ..scaleByDouble(2, 2, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final viewer = InteractiveViewer(
      transformationController: _transform,
      minScale: 1,
      maxScale: 5,
      panEnabled: _zoomed,
      trackpadScrollCausesScale: widget.fullScreen,
      child: Listener(
        onPointerSignal: widget.fullScreen ? null : _consumePreviewMouseWheel,
        child: SizedBox.expand(child: widget.child),
      ),
    );
    if (!widget.fullScreen) return viewer;
    return GestureDetector(
      onDoubleTapDown: (details) => _doubleTapPosition = details.localPosition,
      onDoubleTap: _toggleZoom,
      child: viewer,
    );
  }
}

/// 在真正显示原图首帧之前持续保留缩略图 / 标准图与加载指示，避免切换时黑屏。
class _ProgressiveArtworkImage extends StatefulWidget {
  const _ProgressiveArtworkImage({
    required this.primaryUrl,
    required this.placeholderUrl,
    required this.thumbnailUrl,
    required this.pageIndex,
  });

  final String primaryUrl;
  final String placeholderUrl;
  final String thumbnailUrl;
  final int pageIndex;

  @override
  State<_ProgressiveArtworkImage> createState() =>
      _ProgressiveArtworkImageState();
}

class _ProgressiveArtworkImageState extends State<_ProgressiveArtworkImage> {
  bool _ready = false;
  bool _failed = false;

  @override
  void didUpdateWidget(covariant _ProgressiveArtworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.primaryUrl != widget.primaryUrl) {
      _ready = false;
      _failed = false;
    }
  }

  void _markReady() {
    if (!mounted || _ready) return;
    setState(() => _ready = true);
  }

  void _markFailed() {
    if (!mounted || _failed) return;
    setState(() => _failed = true);
  }

  @override
  Widget build(BuildContext context) {
    final primary = widget.primaryUrl.trim();
    final placeholder = widget.placeholderUrl.trim();
    final thumbnail = widget.thumbnailUrl.trim();
    final thumbnailKey = ValueKey('artwork-page-thumbnail-${widget.pageIndex}');
    final placeholderKey = ValueKey(
      'artwork-page-placeholder-${widget.pageIndex}',
    );
    final imageKey = ValueKey('artwork-page-image-${widget.pageIndex}');
    if (primary.isEmpty) {
      return const ColoredBox(color: _viewerBackground);
    }
    final imageService = AppScope.read(context).imageService;
    final lowRes = thumbnail.isNotEmpty ? thumbnail : placeholder;
    final showThumbnail = !_ready && lowRes.isNotEmpty;
    final showPlaceholder =
        !_ready &&
        placeholder.isNotEmpty &&
        placeholder != primary &&
        placeholder != lowRes;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (showThumbnail)
          Opacity(
            opacity: 0.55,
            child: PixivNetworkImage(
              lowRes,
              key: lowRes == thumbnail ? thumbnailKey : placeholderKey,
              fit: BoxFit.contain,
            ),
          ),
        if (showPlaceholder)
          PixivNetworkImage(
            placeholder,
            key: placeholderKey,
            fit: BoxFit.contain,
          ),
        Image(
          key: imageKey,
          image: PixivCacheImage(primary, imageService: imageService),
          fit: BoxFit.contain,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            final ready = wasSynchronouslyLoaded || frame != null;
            if (ready) {
              WidgetsBinding.instance.addPostFrameCallback((_) => _markReady());
            }
            return Opacity(opacity: ready ? 1 : 0, child: child);
          },
          errorBuilder: (context, error, stackTrace) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _markFailed());
            return const SizedBox.shrink();
          },
        ),
        if (!_ready && !_failed)
          Center(
            child: SizedBox(
              key: ValueKey('artwork-page-loading-${widget.pageIndex}'),
              width: 22,
              height: 22,
              child: const TrBusy(size: 22),
            ),
          ),
      ],
    );
  }
}

class _ViewerMessage extends StatelessWidget {
  const _ViewerMessage({
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: Colors.white70),
          const SizedBox(height: 14),
          TrText(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            background: _viewerBackground,
          ),
          const SizedBox(height: 7),
          TrText(
            detail,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, height: 1.55),
            background: _viewerBackground,
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}

class _DarkPill extends StatelessWidget {
  const _DarkPill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: _darkPillColor,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: child,
    ),
  );
}

class _DarkIconButton extends StatelessWidget {
  const _DarkIconButton({
    this.icon,
    required this.tooltip,
    this.onTap,
    this.trailingLabel,
  });

  final IconData? icon;
  final String? trailingLabel;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final foreground = enabled
        ? Colors.white
        : Colors.white.withValues(alpha: 0.34);
    return TrTooltip(
      tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: trailingLabel == null ? 8 : 10,
              vertical: 8,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) Icon(icon, size: 18, color: foreground),
                if (icon != null && trailingLabel != null)
                  const SizedBox(width: 5),
                if (trailingLabel != null)
                  TrText(
                    trailingLabel!,
                    style: TextStyle(
                      color: enabled ? null : foreground,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, color: ui.muted),
            const SizedBox(width: 4),
            Flexible(
              child: TrText(
                value,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: ui.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        TrText(label, style: ui.caption.copyWith(fontSize: 11.5)),
      ],
    );
  }
}

class _ExpandableCaption extends StatefulWidget {
  const _ExpandableCaption({required this.text});

  final String text;

  @override
  State<_ExpandableCaption> createState() => _ExpandableCaptionState();
}

class _ExpandableCaptionState extends State<_ExpandableCaption> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final needsToggle =
        widget.text.length > 180 || '\n'.allMatches(widget.text).length > 4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectionArea(
          child: TrText(
            widget.text,
            maxLines: _expanded ? null : 6,
            overflow: _expanded ? null : TextOverflow.ellipsis,
            style: TextStyle(
              color: ui.ink.withValues(alpha: 0.86),
              fontSize: 13.5,
              height: 1.7,
            ),
          ),
        ),
        if (needsToggle)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: TextButton(
              onPressed: () => setState(() => _expanded = !_expanded),
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 36),
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              child: TrText(_expanded ? '收起简介' : '展开全部简介'),
            ),
          ),
      ],
    );
  }
}

class _InfoSkeleton extends StatelessWidget {
  const _InfoSkeleton({required this.showHeader});

  final bool showHeader;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (showHeader) ...const [
        Row(
          children: [
            TrSkeleton(width: 42, height: 42, radius: 21),
            SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TrSkeleton(width: 100, height: 13),
                  SizedBox(height: 8),
                  TrSkeleton(width: 160, height: 10),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: 22),
        TrSkeleton(height: 21),
        SizedBox(height: 9),
        TrSkeleton(width: 190, height: 21),
      ],
      ...const [
        SizedBox(height: 24),
        Row(
          children: [
            Expanded(child: TrSkeleton(height: 38)),
            SizedBox(width: 10),
            Expanded(child: TrSkeleton(height: 38)),
            SizedBox(width: 10),
            Expanded(child: TrSkeleton(height: 38)),
            SizedBox(width: 10),
            Expanded(child: TrSkeleton(height: 38)),
          ],
        ),
        SizedBox(height: 24),
        TrSkeleton(height: 46, radius: 23),
        SizedBox(height: 26),
        TrSkeleton(height: 13, width: 80),
        SizedBox(height: 12),
        Row(
          children: [
            TrSkeleton(width: 70, height: 28, radius: 14),
            SizedBox(width: 8),
            TrSkeleton(width: 84, height: 28, radius: 14),
            SizedBox(width: 8),
            TrSkeleton(width: 64, height: 28, radius: 14),
          ],
        ),
      ],
    ],
  );
}
