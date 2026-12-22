import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:window_manager/window_manager.dart';

/// Windows 端无原生边框的窗口外壳：自绘标题栏 + 自绘最小化/最大化/关闭按钮，
/// 并由 [DragToResizeArea] / [DragToMoveArea] 提供与原生窗口一致的操作。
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
    final ui = context.ui;
    return DragToResizeArea(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ui.canvas,
          border: Border.all(color: ui.line),
        ),
        child: ClipRect(
          child: Column(
            children: [
              _WindowTitleBar(section: section, onBack: onBack),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class _WindowTitleBar extends StatefulWidget {
  const _WindowTitleBar({required this.section, this.onBack});

  final String section;
  final VoidCallback? onBack;

  @override
  State<_WindowTitleBar> createState() => _WindowTitleBarState();
}

class _WindowTitleBarState extends State<_WindowTitleBar> {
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
    final theme = Theme.of(context);
    final titleBase = theme.textTheme.labelMedium;
    final sectionBase = theme.textTheme.bodySmall;
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: ui.canvas,
        border: Border(bottom: BorderSide(color: ui.line)),
      ),
      child: Row(
        children: [
          if (widget.onBack != null)
            _CaptionButton(
              icon: LucideIcons.arrowLeft,
              tooltip: '返回',
              onTap: widget.onBack!,
            ),
          Expanded(
            child: DragToMoveArea(
              window: _window,
              child: Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Row(
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: context.accent,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Icon(
                        LucideIcons.sparkles,
                        size: 11,
                        color: readableOn(context.accent),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TrText(
                      'TR Pixiv',
                      style: TextStyle(
                        fontFamily: titleBase?.fontFamily,
                        fontFamilyFallback: titleBase?.fontFamilyFallback,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Container(width: 1, height: 11, color: ui.line),
                    const SizedBox(width: 9),
                    Flexible(
                      child: TrText(
                        widget.section,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: sectionBase?.fontFamily,
                          fontFamilyFallback: sectionBase?.fontFamilyFallback,
                          fontSize: 12,
                          height: 1.1,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _CaptionButton(
            key: const ValueKey('window-minimize'),
            icon: LucideIcons.minus,
            tooltip: '最小化',
            onTap: _minimize,
          ),
          MaximizeButtonArea(
            window: _window,
            child: _CaptionButton(
              key: const ValueKey('window-maximize'),
              icon: _isMaximized ? LucideIcons.copy : LucideIcons.square,
              tooltip: _isMaximized ? '还原窗口' : '最大化',
              onTap: _toggleMaximize,
            ),
          ),
          _CaptionButton(
            key: const ValueKey('window-close'),
            icon: LucideIcons.x,
            tooltip: '关闭',
            isClose: true,
            onTap: _close,
          ),
        ],
      ),
    );
  }
}

class _CaptionButton extends StatefulWidget {
  const _CaptionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isClose = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool isClose;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final close = widget.isClose;
    final foreground = close && _hovered ? Colors.white : ui.ink;
    final background = _hovered
        ? (close ? const Color(0xffc42b1c) : ui.soft)
        : Colors.transparent;
    return Semantics(
      button: true,
      label: widget.tooltip,
      child: TrTooltip(
        widget.tooltip,
        waitDuration: const Duration(milliseconds: 600),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: context.feedbackTime,
              width: 46,
              height: 36,
              alignment: Alignment.center,
              color: background,
              child: Icon(widget.icon, size: 15, color: foreground),
            ),
          ),
        ),
      ),
    );
  }
}
