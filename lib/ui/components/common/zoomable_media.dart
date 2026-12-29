import 'package:flutter/gestures.dart'
    show GestureBinding, PointerScrollEvent, PointerSignalEvent;
import 'package:material_ui/material_ui.dart';

/// 双击缩放与平移容器：全屏模式下支持双击切换 2 倍缩放，
/// 非全屏时吞掉鼠标滚轮事件，交给外层页面翻页。
class ZoomableMedia extends StatefulWidget {
  const ZoomableMedia({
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
  State<ZoomableMedia> createState() => _ZoomableMediaState();
}

class _ZoomableMediaState extends State<ZoomableMedia> {
  Offset _doubleTapPosition = Offset.zero;
  final TransformationController _transform = TransformationController();
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_handleTransformChanged);
  }

  @override
  void didUpdateWidget(covariant ZoomableMedia oldWidget) {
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
