import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../app.dart';
import '../components/business/app_sidebar.dart';
import '../components/common/keep_alive_page.dart';
import '../pages/discover_page.dart';
import '../pages/following_page.dart';
import '../pages/search_page.dart';
import '../pages/settings_page.dart';
import 'open_link.dart';
import 'window_chrome.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, this.showWindowChrome = false});

  final bool showWindowChrome;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _destinations = [
    TrDestination('发现', LucideIcons.compass),
    TrDestination('关注', LucideIcons.users),
    TrDestination('搜索', LucideIcons.search),
    TrDestination('设置', LucideIcons.settings),
  ];
  static const _filterTabs = [
    TrFilterTab('发现', LucideIcons.compass),
    TrFilterTab('关注', LucideIcons.users),
    TrFilterTab('搜索', LucideIcons.search),
    TrFilterTab('设置', LucideIcons.settings),
  ];

  int _index = 0;
  bool _checkedClipboard = false;
  final Set<int> _visited = {0};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_checkedClipboard) return;
    _checkedClipboard = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = AppScope.read(context);
      if (!controller.readClipboardOnLaunch) return;
      // 启动时只静默检查一次剪贴板，识别到作品才提示并自动打开。
      openClipboardArtwork(context);
    });
  }

  void _select(int index) {
    if (_index == index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _visited.add(index);
    setState(() => _index = index);
  }

  Widget _pageFor(int index, {required bool active}) => switch (index) {
    0 => DiscoverPage(active: active),
    1 => FollowingPage(active: active, onOpenSettings: () => _select(3)),
    2 => const SearchPage(),
    3 => const SettingsPage(),
    _ => const SizedBox.shrink(),
  };

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final ui = context.ui;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 960;
    final pages = <Widget>[
      for (var i = 0; i < _destinations.length; i++)
        _visited.contains(i)
            ? _pageFor(i, active: i == _index)
            : const SizedBox.shrink(),
    ];
    final Widget body;
    if (wide) {
      body = Scaffold(
        body: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 232,
                child: AppSidebar(
                  items: _destinations,
                  index: _index,
                  onSelect: _select,
                  controller: controller,
                  showBrand: !widget.showWindowChrome,
                ),
              ),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(color: ui.panel),
                  child: IndexedStack(index: _index, children: pages),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      body = Scaffold(
        body: SafeArea(
          top: true,
          child: TrFloatingFilters(
            _filterTabs,
            _index,
            _select,
            glass: true,
            pageBuilder: (context, index) {
              final media = MediaQuery.of(context);
              return KeepAlivePage(
                child: MediaQuery(
                  data: media.copyWith(
                    padding: media.padding.copyWith(
                      bottom: media.padding.bottom + 80,
                    ),
                  ),
                  child: _pageFor(index, active: index == _index),
                ),
              );
            },
          ),
        ),
      );
    }
    if (!widget.showWindowChrome) return body;
    return AppWindowChrome(section: _destinations[_index].label, child: body);
  }
}
