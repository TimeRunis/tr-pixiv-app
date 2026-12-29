import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'core/controllers/app_controller.dart';
import 'core/services/credential_store.dart';
import 'core/services/network_proxy.dart';
import 'data/pixiv_cache.dart';
import 'data/pixiv_client.dart';
import 'data/clipboard_temp_files.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ClipboardTempFiles.clearOnStartup();
  _configureWindowsFrame();

  await SystemChrome.setApplicationSwitcherDescription(
    const ApplicationSwitcherDescription(
      label: 'TR Pixiv',
      primaryColor: 0xff1478e8,
    ),
  );

  final prefs = await SharedPreferences.getInstance();
  final cache = await PixivCache.open();
  final controller = AppController(
    api: PixivClient(),
    credentials: SecureCredentialStore(),
    prefs: prefs,
    cache: cache,
    onProxyChanged: applyGlobalProxy,
  );
  await controller.initialize();
  runApp(PixivApp(controller: controller));
  unawaited(controller.checkForUpdatesIfDue());
}

/// Windows 上隐藏系统标题栏与边框，由 Flutter 自绘标题栏和窗口按钮接管。
/// 初始尺寸仍由 `windows/runner/main.cpp` 设置；原生 API 不可用时保留系统边框。
void _configureWindowsFrame() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return;
  try {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return;
    window.titleBarStyle = TitleBarStyle.hidden;
    window.title = 'TR Pixiv';
  } catch (_) {
    // 保留原生标题栏作为回退，不影响启动。
  }
}
