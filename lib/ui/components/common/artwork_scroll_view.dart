import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

/// 组合框架滚动列表和回到顶部操作的作品列表容器。
///
/// 控制器由这里统一持有，保证 [TrBackToTop] 与 [CustomScrollView]
/// 使用同一个滚动位置。
class ArtworkScrollView extends StatefulWidget {
  const ArtworkScrollView({super.key, required this.slivers});

  final List<Widget> slivers;

  @override
  State<ArtworkScrollView> createState() => _ArtworkScrollViewState();
}

class _ArtworkScrollViewState extends State<ArtworkScrollView> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final isNarrow = MediaQuery.sizeOf(context).width < 640;
    return TrBackToTop(
      controller: _controller,
      alignment: Alignment.bottomRight,
      padding: EdgeInsets.only(
        right: 16,
        bottom: isNarrow ? bottomInset + 16 : 16,
      ),
      child: TrFastScrollView(controller: _controller, slivers: widget.slivers),
    );
  }
}
