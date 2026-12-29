import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart'
    show PointerDownEvent, kBackMouseButton, kForwardMouseButton;
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import 'core/controllers/app_controller.dart';
import 'core/services/navigation_history.dart';
import 'ui/shell/app_shell.dart';

const _brandBlue = Color(0xff1478e8);
const _brandBlueDark = Color(0xff3b9cff);
const _uiFontFamily = 'Microsoft YaHei UI';
const _uiFontFallback = [
  'Microsoft YaHei',
  'Segoe UI',
  'PingFang SC',
  'Noto Sans CJK SC',
  'sans-serif',
];

ThemeData _pixivTheme({bool dark = false, Color? primary}) {
  final base = trTheme(dark: dark, primary: primary);
  // 框架已经把按钮字号与字重放在 textTheme.labelLarge，FilledButton 不再用
  // 独立的 textStyle 覆盖字体；这里只统一中英文字体与 fallback 即可。
  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: _uiFontFamily,
      fontFamilyFallback: _uiFontFallback,
    ),
    primaryTextTheme: base.primaryTextTheme.apply(
      fontFamily: _uiFontFamily,
      fontFamilyFallback: _uiFontFallback,
    ),
  );
}

class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope 必须放在 PixivApp 下面。');
    return scope!.notifier!;
  }

  static AppController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope 必须放在 PixivApp 下面。');
    return scope!.notifier!;
  }
}

class PixivApp extends StatefulWidget {
  const PixivApp({super.key, required this.controller, this.showWindowChrome});

  final AppController controller;

  /// 覆盖是否绘制 Windows 无边框自绘标题栏。留空时仅在 Windows 上启用；
  /// 测试可显式传入，以便在非 Windows 测试环境验证标题栏。
  final bool? showWindowChrome;

  @override
  State<PixivApp> createState() => _PixivAppState();
}

class _PixivAppState extends State<PixivApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final AppNavigationHistory _navigationHistory = AppNavigationHistory();

  void _handlePointerDown(PointerDownEvent event) {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    if (event.buttons & kBackMouseButton != 0) {
      _navigationHistory.goBack(navigator);
    } else if (event.buttons & kForwardMouseButton != 0) {
      _navigationHistory.goForward(navigator);
    }
  }

  @override
  Widget build(BuildContext context) => AppScope(
    controller: widget.controller,
    child: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _handlePointerDown,
        child: MaterialApp(
          title: 'TR Pixiv',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigatorKey,
          navigatorObservers: [_navigationHistory],
          theme: _pixivTheme(primary: _brandBlue),
          darkTheme: _pixivTheme(dark: true, primary: _brandBlueDark),
          themeMode: widget.controller.themeMode,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('zh', 'CN')],
          builder: (context, child) => TrAdaptiveScope(child: child!),
          home: AppShell(
            showWindowChrome:
                widget.showWindowChrome ??
                (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows),
          ),
        ),
      ),
    ),
  );
}
