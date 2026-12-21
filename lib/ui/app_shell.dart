import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../app.dart';
import '../core/app_controller.dart';
import 'discover_page.dart';
import 'following_page.dart';
import 'open_link.dart';
import 'search_page.dart';
import 'settings_page.dart';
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
    0 => DiscoverPage(active: active, onOpenSearch: () => _select(2)),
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
                child: _Sidebar(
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
        appBar: TrAppBar(
          _destinations[_index].label,
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: TrToolButton(
                controller.signedIn
                    ? LucideIcons.circleUserRound
                    : LucideIcons.logIn,
                controller.signedIn ? '账号与设置' : '登录 pixiv',
                () => _select(3),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: TrFloatingFilters(
            _filterTabs,
            _index,
            _select,
            glass: true,
            pageBuilder: (context, index) {
              final media = MediaQuery.of(context);
              return _KeepAlivePage(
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

class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child});

  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.index,
    required this.onSelect,
    required this.controller,
    required this.showBrand,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final AppController controller;
  final bool showBrand;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return ColoredBox(
      color: ui.canvas,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: ui.line)),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, showBrand ? 22 : 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showBrand) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: context.accent,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          LucideIcons.sparkles,
                          size: 21,
                          color: readableOn(context.accent),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TrText(
                              'TR Pixiv',
                              style: TextStyle(
                                color: ui.ink,
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            TrText('专注看图与发现', style: ui.caption),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
              ] else ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
                  child: TrText(
                    '浏览',
                    style: ui.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
              TrNavigationBar(
                items: _AppShellState._destinations,
                index: index,
                onChanged: onSelect,
                axis: Axis.vertical,
              ),
              const SizedBox(height: 24),
              const TrDivider(),
              const Spacer(),
              _AccountSummary(controller: controller, onTap: () => onSelect(3)),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: TrText(
                  '非 pixiv 官方应用\n作品版权归原作者所有',
                  style: ui.caption.copyWith(height: 1.6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountSummary extends StatelessWidget {
  const _AccountSummary({required this.controller, required this.onTap});

  final AppController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final signedIn = controller.signedIn;
    final subtitle = signedIn
        ? (controller.allowR18 ? '已登录 · R-18 搜索已开启' : '已登录 · 可以使用完整搜索')
        : '未登录 · 点击登录 pixiv';
    return TrRow(
      minHeight: 0,
      padding: const EdgeInsets.all(11),
      spacing: 9,
      borderRadius: BorderRadius.circular(16),
      selected: signedIn,
      backgroundColor: signedIn ? context.selectionTint : ui.canvas,
      borderColor: signedIn ? context.accent : ui.line,
      onTap: onTap,
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: signedIn ? context.accent.withValues(alpha: 0.14) : ui.soft,
          shape: BoxShape.circle,
        ),
        child: Icon(
          signedIn ? LucideIcons.circleCheck : LucideIcons.logIn,
          size: 17,
          color: signedIn ? context.accent : ui.muted,
        ),
      ),
      title: TrText(
        signedIn ? 'pixiv 已连接' : '连接 pixiv 账号',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: ui.ink,
        ),
      ),
      subtitle: TrText(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: ui.caption.copyWith(fontSize: 11.5),
      ),
      trailing: Icon(LucideIcons.chevronRight, size: 15, color: ui.muted),
    );
  }
}
