import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show
        PointerDeviceKind,
        PointerScrollEvent,
        PointerSignalEvent,
        kPrimaryMouseButton;
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart' show Window, WindowManager;

import '../../data/ugoira_codec.dart';

/// 作品查看器的交互状态：翻页、缩放与拖拽手势、控件显隐、全屏，
/// 以及 ugoira 播放（帧索引、播放中、速度与帧定时器）。
///
/// 由 [State] 持有并随其释放；动画时长通过 [animationDuration] 钩子
/// 取自构建时的 `context.feedbackTime`，保持与页面内 setState 一致的行为。
class ArtworkViewerController extends ChangeNotifier {
  ArtworkViewerController({required this._animationDuration});

  final Duration Function() _animationDuration;

  final PageController _pageController = PageController();
  final ScrollController _pagePreviewScrollController = ScrollController();
  final MenuController _imageContextMenuController = MenuController();

  PageController get pageController => _pageController;
  ScrollController get pagePreviewScrollController =>
      _pagePreviewScrollController;
  MenuController get imageContextMenuController => _imageContextMenuController;

  int _pageCount = 0;
  int _pageIndex = 0;
  int? _zoomedPageIndex;
  bool _imageControlsVisible = false;
  bool _ugoiraControlsVisible = false;

  int get pageIndex => _pageIndex;
  int get pageCount => _pageCount;
  int? get zoomedPageIndex => _zoomedPageIndex;
  bool get imageControlsVisible => _imageControlsVisible;
  bool get ugoiraControlsVisible => _ugoiraControlsVisible;
  bool get fullScreen => _fullScreenEntry != null;

  LocalHistoryEntry? _fullScreenEntry;
  Window? _fullScreenWindow;

  int? _imageDragPointer;
  bool _imagePageDragging = false;
  double _imageDragStartOffset = 0;
  double _imageDragDx = 0;
  double _imageDragVelocity = 0;
  Duration _imageDragLastTime = Duration.zero;

  UgoiraPackage? _package;
  int _frameIndex = 0;
  bool _playing = false;
  double _speed = 1;
  Timer? _frameTimer;

  int get frameIndex => _frameIndex;
  bool get playing => _playing;
  String get speedLabel => switch (_speed) {
    0.5 => '0.5×',
    1.0 => '1×',
    _ => '2×',
  };

  bool get _isMobile =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  // ---------------------------------------------------------------- 翻页

  /// 作品图片页装载完成后调用：记录页数、回到第一页并清掉交互残留。
  void setPages(int count) {
    _pageCount = count;
    _pageIndex = 0;
    _zoomedPageIndex = null;
    _imageControlsVisible = false;
    _clearDragState();
    if (_pageController.hasClients) _pageController.jumpToPage(0);
    notifyListeners();
  }

  /// 重新加载整个作品时调用：在 [setPages] 之外再停掉播放与控件状态。
  void resetForLoad() {
    _frameTimer?.cancel();
    _package = null;
    _frameIndex = 0;
    _playing = false;
    _pageIndex = 0;
    _zoomedPageIndex = null;
    _imageControlsVisible = false;
    _ugoiraControlsVisible = false;
    _clearDragState();
    notifyListeners();
  }

  void onPageChanged(int index) {
    _pageIndex = index;
    _zoomedPageIndex = null;
    notifyListeners();
  }

  void goToPage(int index) {
    if (index < 0 || index >= _pageCount) return;
    _pageController.animateToPage(
      index,
      duration: _animationDuration(),
      curve: Curves.easeOutCubic,
    );
  }

  // ---------------------------------------------------------------- 缩放

  void onPageZoomChanged(int index, bool zoomed) {
    if (zoomed) {
      _cancelImagePageDrag();
      if (_zoomedPageIndex != index) {
        _zoomedPageIndex = index;
        notifyListeners();
      }
    } else if (_zoomedPageIndex == index) {
      _zoomedPageIndex = null;
      notifyListeners();
    }
  }

  void clearZoom() {
    if (_zoomedPageIndex == null) return;
    _zoomedPageIndex = null;
    notifyListeners();
  }

  // ------------------------------------------------------------ 拖拽翻页

  void _clearDragState() {
    _imageDragPointer = null;
    _imagePageDragging = false;
    _imageDragDx = 0;
    _imageDragVelocity = 0;
  }

  void _cancelImagePageDrag() {
    final wasDragging = _imagePageDragging;
    _clearDragState();
    if (wasDragging && _pageController.hasClients && _pageCount > 1) {
      final target = (_pageController.page ?? _pageIndex.toDouble())
          .round()
          .clamp(0, _pageCount - 1);
      _pageController.animateToPage(
        target,
        duration: _animationDuration(),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void onPointerDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons & kPrimaryMouseButton == 0) {
      return;
    }
    if (_imageDragPointer != null) {
      // 第二根手指按下：这是缩放手势，交给 InteractiveViewer。
      _cancelImagePageDrag();
      return;
    }
    if (_zoomedPageIndex != null || _pageCount < 2) {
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

  void onPointerMove(PointerMoveEvent event) {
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

  void onPointerUp(PointerUpEvent event) {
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
    target = target.clamp(0, _pageCount - 1);
    _imageDragDx = 0;
    _imageDragVelocity = 0;
    _pageController.animateToPage(
      target,
      duration: _animationDuration(),
      curve: Curves.easeOutCubic,
    );
  }

  void onPointerCancel(PointerCancelEvent event) {
    if (event.pointer == _imageDragPointer) _cancelImagePageDrag();
  }

  void handlePreviewPointerSignal(PointerSignalEvent event) {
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

  // ------------------------------------------------------------ 控件显隐

  void toggleImageControls() {
    _imageControlsVisible = !_imageControlsVisible;
    notifyListeners();
  }

  void toggleUgoiraControls() {
    _ugoiraControlsVisible = !_ugoiraControlsVisible;
    notifyListeners();
  }

  void showImageContextMenu(Offset position) {
    _imageContextMenuController.open(position: position);
  }

  // ---------------------------------------------------------------- 全屏

  void toggleFullScreen(ModalRoute route) {
    if (fullScreen) {
      _fullScreenEntry!.remove();
      return;
    }
    // 在同一路由中展开画面，系统返回键和鼠标侧键会先退出全屏。
    final entry = LocalHistoryEntry(
      onRemove: () {
        _restoreSystemUi();
        _fullScreenEntry = null;
        _zoomedPageIndex = null;
        notifyListeners();
      },
    );
    route.addLocalHistoryEntry(entry);
    _fullScreenEntry = entry;
    _zoomedPageIndex = null;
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
    notifyListeners();
  }

  void exitFullScreen() => _fullScreenEntry?.remove();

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

  // ------------------------------------------------------------ ugoira 播放

  /// 流式解码发布帧包。[reset] 为 true 时是首次发布：从头播放；
  /// 否则只替换帧包并保留当前帧索引（越界时归零）。
  void publishUgoira(
    UgoiraPackage package, {
    required bool autoPlay,
    required bool reset,
  }) {
    _package = package;
    if (reset) {
      _frameIndex = 0;
      _playing = autoPlay;
      if (_playing) {
        _scheduleFrame();
      } else {
        notifyListeners();
      }
    } else {
      if (_frameIndex >= package.frames.length) _frameIndex = 0;
      notifyListeners();
    }
  }

  void resetPlayback() {
    _frameTimer?.cancel();
    _package = null;
    _frameIndex = 0;
    _playing = false;
    _ugoiraControlsVisible = false;
    notifyListeners();
  }

  void _scheduleFrame() {
    _frameTimer?.cancel();
    final package = _package;
    if (!_playing || package == null || package.frames.isEmpty) return;
    final index = _frameIndex.clamp(0, package.frames.length - 1);
    final delay = (package.frames[index].delayMs / _speed).round().clamp(
      15,
      60000,
    );
    _frameTimer = Timer(Duration(milliseconds: delay), () {
      if (!_playing || _package == null) return;
      final current = _package!;
      _frameIndex = (_frameIndex + 1) % current.frames.length;
      notifyListeners();
      _scheduleFrame();
    });
  }

  void togglePlay() {
    final package = _package;
    if (package == null || package.frames.isEmpty) return;
    _playing = !_playing;
    if (_playing) {
      _scheduleFrame();
    } else {
      _frameTimer?.cancel();
    }
    notifyListeners();
  }

  void cycleSpeed() {
    _speed = switch (_speed) {
      0.5 => 1.0,
      1.0 => 2.0,
      _ => 0.5,
    };
    if (_playing) _scheduleFrame();
    notifyListeners();
  }

  /// 打开导出面板或跳转标签搜索前暂停播放。
  void pauseForNavigation() {
    _frameTimer?.cancel();
    if (!_playing) return;
    _playing = false;
    notifyListeners();
  }

  /// 导航返回后恢复播放；帧包已不存在时静默跳过。
  void resumeAfterNavigation() {
    final package = _package;
    if (package == null || package.frames.isEmpty) return;
    _playing = true;
    _scheduleFrame();
    notifyListeners();
  }

  @override
  void dispose() {
    if (fullScreen) _restoreSystemUi();
    _frameTimer?.cancel();
    _pageController.dispose();
    _pagePreviewScrollController.dispose();
    super.dispose();
  }
}
