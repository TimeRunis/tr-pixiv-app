import 'package:material_ui/material_ui.dart';

/// 被返回的 MaterialPageRoute 可以通过「鼠标前进键」重新打开。
class _ForwardPage {
  const _ForwardPage(this.builder);

  factory _ForwardPage.fromRoute(MaterialPageRoute<dynamic> route) =>
      _ForwardPage(route.builder);

  final WidgetBuilder builder;

  MaterialPageRoute<void> toRoute() =>
      MaterialPageRoute<void>(builder: builder);
}

/// 为桌面鼠标返回 / 前进键维护一个简单的页面前进栈。
///
/// 返回键直接走 Navigator.maybePop；页面被正常弹出时记录其 builder，前进键
/// 重新创建同样的 MaterialPageRoute。发生新的普通跳转时清空前进栈，行为与
/// 浏览器一致。对话框 / 菜单不是 MaterialPageRoute，不会进入该历史。
class AppNavigationHistory extends NavigatorObserver {
  final List<_ForwardPage> _forward = [];
  bool _replayingForward = false;

  bool get canGoForward => _forward.isNotEmpty;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_replayingForward) {
      _replayingForward = false;
      return;
    }
    if (route is MaterialPageRoute) _forward.clear();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! MaterialPageRoute) return;
    _forward.add(_ForwardPage.fromRoute(route));
    if (_forward.length > 20) _forward.removeAt(0);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (_replayingForward) return;
    if (newRoute is MaterialPageRoute) _forward.clear();
  }

  Future<bool> goBack(NavigatorState? navigator) async {
    if (navigator == null) return false;
    return navigator.maybePop();
  }

  void goForward(NavigatorState? navigator) {
    if (navigator == null || _forward.isEmpty) return;
    final page = _forward.removeLast();
    _replayingForward = true;
    try {
      navigator.push<void>(page.toRoute());
    } catch (_) {
      _replayingForward = false;
      _forward.add(page);
      rethrow;
    }
  }
}
