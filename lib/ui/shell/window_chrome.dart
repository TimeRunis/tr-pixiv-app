import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:window_manager/window_manager.dart';

/// Windows 端无原生边框的窗口外壳：标题栏、边框与三个窗口按钮由框架
/// [TrWindowFrame] 绘制，本文件只负责把拖动、最小化、最大化与关闭回调
/// 接到 window_manager 宿主窗口，并用 [DragToResizeArea] 提供缩放手柄。
class AppWindowChrome extends StatelessWidget {
  const AppWindowChrome({
    super.key,
    required this.section,
    required this.child,
    this.onBack,
  });

  final String section;
  final Widget child;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    // 标题栏区域不在 Scaffold/Material 内，缺 DefaultTextStyle 时
    // TrText 会继承 Flutter 的 fallback 样式（带下划线），这里补一层。
    return Material(
      color: context.ui.canvas,
      child: DragToResizeArea(
        child: _TrWindowFrameHost(
          section: section,
          onBack: onBack,
          child: child,
        ),
      ),
    );
  }
}

class _TrWindowFrameHost extends StatefulWidget {
  const _TrWindowFrameHost({
    required this.section,
    required this.child,
    this.onBack,
  });

  final String section;
  final Widget child;
  final VoidCallback? onBack;

  @override
  State<_TrWindowFrameHost> createState() => _TrWindowFrameHostState();
}

class _TrWindowFrameHostState extends State<_TrWindowFrameHost> {
  Window? _window;
  ListenerId? _listenerId;
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    try {
      final window = WindowManager.instance.getCurrent();
      _window = window;
      if (window == null) return;
      _isMaximized = window.isMaximized;
      _listenerId = window.addListener(_onWindowEvent);
    } catch (_) {
      // 原生窗口 API 不可用（例如在非桌面环境）时仍保持界面可用。
    }
  }

  @override
  void dispose() {
    final window = _window;
    final listenerId = _listenerId;
    if (window != null && listenerId != null) {
      try {
        window.removeListener(listenerId);
      } catch (_) {
        // 原生窗口可能已随退出释放。
      }
    }
    super.dispose();
  }

  void _onWindowEvent(WindowEvent event) {
    if (!mounted) return;
    if (event is WindowMaximizedEvent || event is WindowRestoredEvent) {
      setState(() => _isMaximized = _window?.isMaximized ?? false);
    }
  }

  void _startDragging() {
    try {
      _window?.startDragging();
    } catch (_) {}
  }

  void _minimize() {
    try {
      _window?.minimize();
    } catch (_) {}
  }

  void _toggleMaximize() {
    final window = _window;
    if (window == null) return;
    try {
      if (window.isMaximized) {
        window.unmaximize();
      } else {
        window.maximize();
      }
      if (mounted) setState(() => _isMaximized = window.isMaximized);
    } catch (_) {}
  }

  void _close() {
    try {
      _window?.close();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final onBack = widget.onBack;
    return TrWindowFrame(
      title: widget.section,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onBack != null) ...[
            TrToolButton(
              LucideIcons.arrowLeft,
              '返回',
              onBack,
              foregroundColor: ui.ink,
            ),
            SizedBox(width: adaptive.space(2)),
          ],
          Container(
            width: adaptive.componentSize(18),
            height: adaptive.componentSize(18),
            decoration: BoxDecoration(
              color: context.accent,
              borderRadius: BorderRadius.circular(adaptive.componentSize(5)),
            ),
            child: Center(
              child: TrIcon(
                LucideIcons.sparkles,
                size: 11,
                color: readableOn(context.accent),
              ),
            ),
          ),
          SizedBox(width: adaptive.space(8)),
          TrText('TR Pixiv', variant: TrTextVariant.caption, bold: true),
          SizedBox(width: adaptive.space(9)),
          Container(
            width: 1,
            height: adaptive.componentSize(11),
            color: ui.line,
          ),
        ],
      ),
      isMaximized: _isMaximized,
      onDragStart: _startDragging,
      onMinimize: _minimize,
      onToggleMaximize: _toggleMaximize,
      onClose: _close,
      titleBarHeight: 36,
      borderRadius: BorderRadius.zero,
      child: widget.child,
    );
  }
}
