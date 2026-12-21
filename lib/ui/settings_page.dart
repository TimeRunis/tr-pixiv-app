import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../core/app_controller.dart';
import '../core/app_update.dart';
import '../core/formatters.dart';
import '../core/local_files.dart';
import '../core/network_proxy.dart';
import '../data/pixiv_cache.dart';
import 'login_sheet.dart';
import 'open_link.dart';
import 'widgets.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final Set<String> _expandedSections = {};

  bool _isExpanded(String id) => _expandedSections.contains(id);

  void _toggleSection(String id) {
    setState(() {
      if (!_expandedSections.add(id)) _expandedSections.remove(id);
    });
  }

  Future<void> _login(BuildContext context) async {
    final ok = await showPixivLoginDialog(context);
    if (ok && context.mounted) {
      showTrToast(context, '已登录 pixiv，会话已验证。');
    }
  }

  Future<void> _manualLogin(BuildContext context) async {
    final ok = await showManualSessionDialog(context);
    if (ok && context.mounted) {
      showTrToast(context, '已登录 pixiv，会话已验证。');
    }
  }

  Future<void> _signOut(BuildContext context, AppController controller) async {
    final confirmed = await showTrConfirm(
      context,
      '退出 pixiv 登录？',
      '退出后会清除本机保存的 Session ID，并关闭 R-18 搜索。',
      '退出登录',
    );
    if (!confirmed || !context.mounted) return;
    await controller.signOut();
    try {
      await CookieManager.instance().deleteAllCookies();
    } catch (_) {
      // 网页登录组件不可用或没有 Cookies 时无需处理。
    }
    if (context.mounted) showTrToast(context, '已退出 pixiv 登录。');
  }

  Future<void> _openPixiv(BuildContext context, String url) async {
    try {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && context.mounted) showTrToast(context, '无法打开系统浏览器。');
    } catch (_) {
      if (context.mounted) showTrToast(context, '无法打开系统浏览器。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final ui = context.ui;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final baseSide = width < 640 ? 16.0 : 28.0;
        final side = math.max(baseSide, (width - 880) / 2);
        return TrFastScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                side,
                26,
                side,
                38 + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TrText(
                      '设置',
                      style: ui.heading.copyWith(
                        fontSize: 30,
                        letterSpacing: -0.9,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TrText(
                      '管理 pixiv 账号、内容偏好与本地浏览数据。',
                      style: ui.caption.copyWith(fontSize: 13.5, height: 1.5),
                    ),
                    const SizedBox(height: 24),
                    if (controller.credentialWarning != null) ...[
                      TrNotice(
                        controller.credentialWarning!,
                        tone: TrTone.danger,
                      ),
                      const SizedBox(height: 16),
                    ],
                    const SectionHeader(
                      title: 'pixiv 账号',
                      subtitle: '登录后可解锁完整搜索和 R-18 分级筛选',
                      icon: LucideIcons.circleUserRound,
                    ),
                    const SizedBox(height: 12),
                    _AccountCard(
                      controller: controller,
                      onLogin: () => _login(context),
                      onManualLogin: () => _manualLogin(context),
                      onSignOut: () => _signOut(context, controller),
                    ),
                    const SizedBox(height: 26),
                    const SectionHeader(
                      title: '外观',
                      subtitle: '主题与默认图片画质',
                      icon: LucideIcons.sun,
                    ),
                    const SizedBox(height: 12),
                    TrCard(
                      padding: const EdgeInsets.all(8),
                      child: TrTabs(
                        const ['跟随系统', '浅色', '深色'],
                        _themeIndex(controller.themeMode),
                        (index) =>
                            controller.setThemeMode(ThemeMode.values[index]),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ImageQualitySettingCard(controller: controller),
                    const SizedBox(height: 26),
                    _SettingsFold(
                      title: '浏览与链接',
                      subtitle: '让 pixiv 链接更快地变成正在看的作品',
                      expanded: _isExpanded('browse'),
                      onToggle: () => _toggleSection('browse'),
                      child: TrCard(
                        padding: const EdgeInsets.all(6),
                        child: Column(
                          children: [
                            TrSwitch(
                              '启动时读取剪贴板中的 pixiv 链接',
                              value: controller.readClipboardOnLaunch,
                              onChanged: controller.setReadClipboardOnLaunch,
                              subtitle: '打开应用时识别剪贴板里的作品链接并自动打开；只读取文本，不会上传。',
                            ),
                            const Divider(),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        TrText(
                                          '立即读取剪贴板',
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: ui.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        TrText(
                                          '支持作品链接、分享文案和纯数字作品 ID。',
                                          style: ui.caption,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  TrButton(
                                    '读取',
                                    style: TrButtonStyle.secondary,
                                    icon: LucideIcons.clipboardPaste,
                                    onPressed: () => openClipboardArtwork(
                                      context,
                                      quietIfMissing: false,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(),
                            _ProxySettingField(controller: controller),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _SettingsFold(
                      title: '缓存',
                      subtitle: '缓存文件夹与大小上限均可自定义；默认不限制大小，超出上限时清理最久未使用的文件',
                      expanded: _isExpanded('cache'),
                      onToggle: () => _toggleSection('cache'),
                      child: _CacheSettingsCard(controller: controller),
                    ),
                    const SizedBox(height: 16),
                    _SettingsFold(
                      title: '本地数据',
                      subtitle: '浏览记录与搜索历史只保存在这台设备上',
                      expanded: _isExpanded('data'),
                      onToggle: () => _toggleSection('data'),
                      child: TrCard(
                        padding: const EdgeInsets.all(6),
                        child: Column(
                          children: [
                            _DataRow(
                              title: '搜索历史',
                              subtitle:
                                  '${controller.searchHistory.length} 条记录',
                              actionLabel: '清空',
                              onAction: controller.searchHistory.isEmpty
                                  ? null
                                  : () async {
                                      await controller.clearSearchHistory();
                                      if (context.mounted) {
                                        showTrToast(context, '已清空搜索历史。');
                                      }
                                    },
                            ),
                            const Divider(),
                            _DataRow(
                              title: '最近浏览',
                              subtitle:
                                  '${controller.recentArtworks.length} 件作品',
                              actionLabel: '清空',
                              onAction: controller.recentArtworks.isEmpty
                                  ? null
                                  : () async {
                                      await controller.clearRecent();
                                      if (context.mounted) {
                                        showTrToast(context, '已清空最近浏览。');
                                      }
                                    },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _SettingsFold(
                      title: '更新',
                      subtitle: '检查新版本、自动下载更新包，并选择更新检查频率',
                      expanded: _isExpanded('update'),
                      onToggle: () => _toggleSection('update'),
                      child: _UpdateSettingsCard(controller: controller),
                    ),
                    const SizedBox(height: 16),
                    _SettingsFold(
                      title: '关于',
                      subtitle: '一个专注浏览、搜索与动图导出的第三方客户端',
                      expanded: _isExpanded('about'),
                      onToggle: () => _toggleSection('about'),
                      child: TrCard(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      TrText(
                                        'TR Pixiv',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: ui.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      TrText(
                                        '版本 $appVersion · 第三方非官方客户端',
                                        style: ui.caption,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            TrText(
                              '界面使用本地 tr_flutter_ui 组件库。浏览与搜索通过 pixiv 网页端接口完成；账号会话只保存在系统安全存储中，并仅发送给 pixiv.net。',
                              style: ui.caption.copyWith(
                                fontSize: 13,
                                height: 1.65,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 4,
                              children: [
                                TrLink(
                                  'pixiv 官网',
                                  icon: LucideIcons.externalLink,
                                  onTap: () => _openPixiv(
                                    context,
                                    'https://www.pixiv.net/',
                                  ),
                                ),
                                TrLink(
                                  'pixiv 服务条款',
                                  icon: LucideIcons.externalLink,
                                  onTap: () => _openPixiv(
                                    context,
                                    'https://policies.pixiv.net/zh-hans/terms.html',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            TrText(
                              '本应用与 pixiv 株式会社无关联。作品与角色版权归原作者及权利方所有，请遵守创作者的发布规则，不要将作品用于未经许可的商业用途。',
                              style: ui.caption.copyWith(height: 1.6),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: TrText('TR Pixiv · 专注于发现与欣赏', style: ui.caption),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  int _themeIndex(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 1,
    ThemeMode.dark => 2,
    ThemeMode.system => 0,
  };
}

class _SettingsFold extends StatelessWidget {
  const _SettingsFold({
    required this.title,
    required this.subtitle,
    required this.expanded,
    required this.onToggle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) => TrAccordion(
    title: title,
    expanded: expanded,
    onChanged: (_) => onToggle(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrText(subtitle, style: context.ui.caption),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _ImageQualitySettingCard extends StatelessWidget {
  const _ImageQualitySettingCard({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return TrCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TrText(
            '默认图片画质',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: ui.ink,
            ),
          ),
          const SizedBox(height: 3),
          TrText(
            '标准图为 1200px，加载更快；原图更清晰、体积更大。查看器里仍可临时切换。',
            style: ui.caption.copyWith(height: 1.5),
          ),
          const SizedBox(height: 10),
          TrTabs(
            const ['标准', '原图'],
            controller.defaultOriginalImage ? 1 : 0,
            (index) => controller.setDefaultOriginalImage(index == 1),
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.controller,
    required this.onLogin,
    required this.onManualLogin,
    required this.onSignOut,
  });

  final AppController controller;
  final VoidCallback onLogin;
  final VoidCallback onManualLogin;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final signedIn = controller.signedIn;
    return TrCard(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: signedIn ? context.selectionTint : ui.soft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    signedIn ? LucideIcons.circleCheck : LucideIcons.userRound,
                    size: 20,
                    color: signedIn ? context.accent : ui.muted,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TrText(
                        signedIn ? 'pixiv 已连接' : '尚未登录 pixiv',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: ui.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      TrText(
                        signedIn ? '会话已在系统安全存储中验证并保存' : '全年龄浏览与搜索无需登录；完整选项需要账号',
                        style: ui.caption.copyWith(height: 1.45),
                      ),
                    ],
                  ),
                ),
                if (signedIn) ...[
                  const SizedBox(width: 8),
                  TrButton(
                    '退出登录',
                    style: TrButtonStyle.secondary,
                    icon: LucideIcons.logOut,
                    onPressed: onSignOut,
                  ),
                ],
              ],
            ),
          ),
          if (!signedIn)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
              child: Wrap(
                spacing: 9,
                runSpacing: 8,
                children: [
                  TrButton(
                    '登录 pixiv',
                    icon: LucideIcons.logIn,
                    onPressed: onLogin,
                  ),
                  TrButton(
                    '手动填写 Session ID',
                    style: TrButtonStyle.secondary,
                    icon: LucideIcons.lock,
                    onPressed: onManualLogin,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          const Divider(),
          TrSwitch(
            '允许搜索 R-18 内容',
            value: controller.allowR18,
            onChanged: signedIn ? controller.setAllowR18 : null,
            subtitle: signedIn
                ? '默认关闭。开启后，仍需要在搜索筛选里选择「R-18」才会只显示成人内容；关注页的范围请到关注页单独切换。'
                : '需要先登录 pixiv 才能开启，默认关闭。',
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _DataRow extends StatelessWidget {
  const _DataRow({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return TrRow(
      minHeight: 0,
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      spacing: 8,
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
      title: TrText(title, style: TextStyle(fontSize: 14, color: ui.ink)),
      subtitle: TrText(subtitle, style: ui.caption),
      trailing: TextButton(onPressed: onAction, child: TrText(actionLabel)),
    );
  }
}

class _ProxySettingField extends StatefulWidget {
  const _ProxySettingField({required this.controller});

  final AppController controller;

  @override
  State<_ProxySettingField> createState() => _ProxySettingFieldState();
}

class _ProxySettingFieldState extends State<_ProxySettingField> {
  late final TextEditingController _host;
  late final TextEditingController _port;
  ProxyProtocol _protocol = ProxyProtocol.http;
  String? _error;
  String? _busyAction;
  ProxyTestResult? _testResult;

  bool get _busy => _busyAction != null;

  ProxyEndpoint? get _savedEndpoint {
    try {
      return ProxyEndpoint.tryParse(widget.controller.proxyUrl);
    } on FormatException {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    final endpoint = _savedEndpoint;
    _protocol = endpoint?.protocol ?? ProxyProtocol.http;
    _host = TextEditingController(text: endpoint?.host ?? '');
    _port = TextEditingController(
      text: endpoint == null ? '' : '${endpoint.port}',
    );
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  String? _validatedUrl() {
    try {
      final url = normalizeProxyParts(_protocol, _host.text, _port.text);
      if (mounted) {
        setState(() {
          _error = null;
          _testResult = null;
        });
      }
      return url;
    } on FormatException catch (error) {
      setState(() {
        _error = error.message;
        _testResult = null;
      });
      return null;
    }
  }

  Future<void> _run(String action, Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busyAction = action);
    try {
      await work();
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '操作失败，请稍后重试。');
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  Future<void> _test() async {
    final url = _validatedUrl();
    if (url == null) return;
    await _run('test', () async {
      final result = await widget.controller.testProxy(url);
      if (!mounted) return;
      setState(() {
        _testResult = result;
        _error = result.ok ? null : result.message;
      });
    });
  }

  Future<void> _save() async {
    final url = _validatedUrl();
    if (url == null) return;
    await _run('save', () async {
      await widget.controller.setProxyUrl(url);
      if (!mounted) return;
      final endpoint = ProxyEndpoint.tryParse(url);
      setState(() {
        _error = null;
        _testResult = null;
        if (endpoint != null) {
          _protocol = endpoint.protocol;
          _host.text = endpoint.host;
          _port.text = '${endpoint.port}';
        }
      });
      showTrToast(context, '代理已保存并应用：$url');
    });
  }

  Future<void> _clear() async {
    await _run('clear', () async {
      await widget.controller.setProxyUrl('');
      if (!mounted) return;
      setState(() {
        _protocol = ProxyProtocol.http;
        _host.clear();
        _port.clear();
        _error = null;
        _testResult = null;
      });
      showTrToast(context, '已清除代理设置，应用将直连 pixiv。');
    });
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final protocolField = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final item in ProxyProtocol.values)
          TagPill(
            label: item.label,
            dense: true,
            selected: _protocol == item,
            onTap: _busy
                ? null
                : () => setState(() {
                    _protocol = item;
                    _testResult = null;
                  }),
          ),
      ],
    );
    final protocolBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 5),
          child: TrText('协议', style: ui.caption),
        ),
        protocolField,
      ],
    );
    final hostField = TrInput(
      controller: _host,
      label: 'IP / 主机',
      hint: '127.0.0.1',
      icon: LucideIcons.globe,
      enabled: !_busy,
      onSubmitted: (_) => _test(),
    );
    final portField = TrInput(
      controller: _port,
      label: '端口',
      hint: '7897',
      keyboardType: TextInputType.number,
      enabled: !_busy,
      onSubmitted: (_) => _test(),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.globe, size: 16, color: context.accent),
              const SizedBox(width: 8),
              TrText(
                '代理连接',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ui.ink,
                ),
              ),
              const Spacer(),
              if (widget.controller.proxyUrl != null)
                TextButton(
                  onPressed: _busy ? null : _clear,
                  child: const TrText('清除代理'),
                ),
            ],
          ),
          const SizedBox(height: 5),
          TrText(
            '分别填写协议、IP（或主机）与端口，支持 HTTP 与 SOCKS5。保存后 API、图片与动图下载都会立即使用该代理；「测试连接」会用当前输入请求一次 pixiv，但不会保存。',
            style: ui.caption.copyWith(height: 1.5),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 540) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    protocolBlock,
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: hostField),
                        const SizedBox(width: 10),
                        SizedBox(width: 100, child: portField),
                      ],
                    ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 174, child: protocolBlock),
                  const SizedBox(width: 10),
                  Expanded(child: hostField),
                  const SizedBox(width: 10),
                  SizedBox(width: 100, child: portField),
                ],
              );
            },
          ),
          if (_testResult != null) ...[
            const SizedBox(height: 12),
            TrNotice(
              _testResult!.ok
                  ? '${_testResult!.message} · 尚未保存'
                  : _testResult!.message,
              tone: _testResult!.ok ? TrTone.success : TrTone.danger,
            ),
          ] else if (_error != null) ...[
            const SizedBox(height: 12),
            TrNotice(_error!, tone: TrTone.danger),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 9,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TrButton(
                '测试连接',
                style: TrButtonStyle.secondary,
                icon: LucideIcons.globe,
                loading: _busyAction == 'test',
                onPressed: _busy ? null : _test,
              ),
              TrButton(
                '保存并应用',
                icon: LucideIcons.check,
                loading: _busyAction == 'save',
                onPressed: _busy ? null : _save,
              ),
              if (widget.controller.proxyUrl != null)
                TrText('已生效：${widget.controller.proxyUrl}', style: ui.caption),
            ],
          ),
        ],
      ),
    );
  }
}

class _CacheSettingsCard extends StatefulWidget {
  const _CacheSettingsCard({required this.controller});

  final AppController controller;

  @override
  State<_CacheSettingsCard> createState() => _CacheSettingsCardState();
}

class _CacheSettingsCardState extends State<_CacheSettingsCard> {
  CacheStats? _stats;
  String? _busyKind;
  bool _folderBusy = false;
  bool _limitBusy = false;
  String? _folderError;
  String? _limitError;
  late final TextEditingController _imageLimit;
  late final TextEditingController _ugoiraLimit;

  bool get _busy => _busyKind != null || _folderBusy || _limitBusy;

  @override
  void initState() {
    super.initState();
    _imageLimit = TextEditingController(
      text: _limitText(widget.controller.cache.imageLimit),
    );
    _ugoiraLimit = TextEditingController(
      text: _limitText(widget.controller.cache.ugoiraLimit),
    );
    _refresh();
  }

  @override
  void dispose() {
    _imageLimit.dispose();
    _ugoiraLimit.dispose();
    super.dispose();
  }

  String _limitText(int bytes) =>
      bytes <= 0 ? '' : '${(bytes / (1024 * 1024)).round()}';

  Future<void> _refresh() async {
    final stats = await widget.controller.cache.stats();
    if (mounted) setState(() => _stats = stats);
  }

  Future<void> _clear(String kind) async {
    if (_busy) return;
    setState(() => _busyKind = kind);
    try {
      if (kind == 'images') {
        await widget.controller.cache.clearImages();
      } else if (kind == 'ugoira') {
        await widget.controller.cache.clearUgoira();
      } else {
        await widget.controller.cache.clearAll();
      }
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      await _refresh();
      if (mounted) {
        showTrToast(context, switch (kind) {
          'images' => '图片缓存已清理。',
          'ugoira' => '动图缓存已清理。',
          _ => '全部缓存已清理。',
        });
      }
    } finally {
      if (mounted) setState(() => _busyKind = null);
    }
  }

  Future<void> _openFolder() async {
    final path = widget.controller.cacheDirectoryPath;
    if (path == null) return;
    final opened = await openLocalDirectory(path);
    if (!opened && mounted) {
      showTrToast(context, '无法打开缓存文件夹，请检查路径后重试。');
    }
  }

  Future<void> _changeFolder() async {
    if (_busy) return;
    String? path;
    try {
      path = await widget.controller.pickCacheDirectory();
    } catch (_) {
      if (mounted) {
        setState(() => _folderError = '无法打开系统的文件夹选择器。');
      }
      return;
    }
    if (path == null || !mounted) return;
    final current = widget.controller.cacheDirectoryPath;
    if (current != null && path.trim() == current.trim()) {
      showTrToast(context, '已经是当前缓存文件夹。');
      return;
    }
    final confirmed = await showTrConfirm(
      context,
      '更改缓存文件夹？',
      '现有缓存文件会复制迁移到新位置，全部成功后才切换到新文件夹。\n\n$path',
      '迁移并切换',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _folderBusy = true;
      _folderError = null;
    });
    try {
      final result = await widget.controller.relocateCacheDirectory(path);
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      showTrToast(
        context,
        result.changed
            ? '缓存文件夹已更改，已迁移 ${result.files} 个文件（${formatBytes(result.bytes)}）。'
            : '缓存文件夹没有变化。',
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _folderError = error is CacheMigrationException
              ? error.message
              : '更改缓存文件夹失败，原缓存仍保留：$error';
        });
      }
    } finally {
      if (mounted) setState(() => _folderBusy = false);
    }
  }

  Future<void> _applyLimits() async {
    if (_busy) return;
    int? parse(TextEditingController controller) {
      final raw = controller.text.trim();
      if (raw.isEmpty) return 0;
      final value = int.tryParse(raw);
      return value == null || value < 0 ? null : value;
    }

    final image = parse(_imageLimit);
    final ugoira = parse(_ugoiraLimit);
    if (image == null || ugoira == null) {
      setState(() {
        _limitError = '请输入不小于 0 的整数 MB；留空或填 0 表示不限制。';
      });
      return;
    }
    setState(() {
      _limitBusy = true;
      _limitError = null;
      _folderError = null;
    });
    try {
      await widget.controller.setCacheLimits(
        imageMegabytes: image,
        ugoiraMegabytes: ugoira,
      );
      if (!mounted) return;
      _imageLimit.text = _limitText(widget.controller.cache.imageLimit);
      _ugoiraLimit.text = _limitText(widget.controller.cache.ugoiraLimit);
      await _refresh();
      if (mounted) showTrToast(context, '缓存大小上限已更新。');
    } catch (error) {
      if (mounted) {
        setState(() => _limitError = '保存缓存大小上限失败：$error');
      }
    } finally {
      if (mounted) setState(() => _limitBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final controller = widget.controller;
    final enabled = controller.cache.enabled;
    final stats = _stats ?? CacheStats.empty;
    if (!enabled) {
      return TrCard(
        padding: const EdgeInsets.all(14),
        child: TrText('当前环境未启用磁盘缓存。', style: ui.caption),
      );
    }
    final path = controller.cacheDirectoryPath ?? '';
    final imageLimit = controller.cacheImageLimitMb;
    final ugoiraLimit = controller.cacheUgoiraLimitMb;
    final imageLabel = imageLimit <= 0 ? '不限' : '$imageLimit MB';
    final ugoiraLabel = ugoiraLimit <= 0 ? '不限' : '$ugoiraLimit MB';
    return TrCard(
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.folderOpen,
                      size: 16,
                      color: context.accent,
                    ),
                    const SizedBox(width: 8),
                    TrText(
                      '缓存文件夹',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: ui.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TrText(
                  path.isEmpty ? '未设置' : path,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: ui.caption.copyWith(height: 1.45),
                ),
                if (controller.cacheWarning != null) ...[
                  const SizedBox(height: 8),
                  TrNotice(controller.cacheWarning!, tone: TrTone.danger),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TrButton(
                      '打开文件夹',
                      style: TrButtonStyle.secondary,
                      icon: LucideIcons.folderOpen,
                      onPressed: _busy ? null : _openFolder,
                    ),
                    TrButton(
                      '更改文件夹',
                      style: TrButtonStyle.secondary,
                      icon: LucideIcons.folderInput,
                      loading: _folderBusy,
                      onPressed: _busy ? null : _changeFolder,
                    ),
                  ],
                ),
                if (_folderError != null) ...[
                  const SizedBox(height: 8),
                  TrNotice(_folderError!, tone: TrTone.danger),
                ],
              ],
            ),
          ),
          const Divider(),
          _CacheRow(
            title: '图片缓存',
            subtitle: '缩略图与原图 · ${stats.imageFiles} 个文件',
            bytes: stats.imageBytes,
            busy: _busyKind == 'images',
            onClear: stats.imageFiles == 0 || _busy
                ? null
                : () => _clear('images'),
          ),
          const Divider(),
          _CacheRow(
            title: '动图缓存',
            subtitle: 'Ugoira 帧包 · ${stats.ugoiraFiles} 个文件',
            bytes: stats.ugoiraBytes,
            busy: _busyKind == 'ugoira',
            onClear: stats.ugoiraFiles == 0 || _busy
                ? null
                : () => _clear('ugoira'),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TrText(
                  '缓存大小上限',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ui.ink,
                  ),
                ),
                const SizedBox(height: 4),
                TrText(
                  '默认不限制。留空或填 0 表示不限制；超过上限时自动清理最久未使用的缓存文件。',
                  style: ui.caption.copyWith(height: 1.5),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 152,
                      child: TrInput(
                        controller: _imageLimit,
                        label: '图片上限 (MB)',
                        hint: '不限',
                        keyboardType: TextInputType.number,
                        enabled: !_busy,
                        onSubmitted: (_) => _applyLimits(),
                      ),
                    ),
                    SizedBox(
                      width: 152,
                      child: TrInput(
                        controller: _ugoiraLimit,
                        label: '动图上限 (MB)',
                        hint: '不限',
                        keyboardType: TextInputType.number,
                        enabled: !_busy,
                        onSubmitted: (_) => _applyLimits(),
                      ),
                    ),
                    TrButton(
                      '应用上限',
                      style: TrButtonStyle.secondary,
                      icon: LucideIcons.check,
                      loading: _limitBusy,
                      onPressed: _busy ? null : _applyLimits,
                    ),
                  ],
                ),
                if (_limitError != null) ...[
                  const SizedBox(height: 8),
                  TrNotice(_limitError!, tone: TrTone.danger),
                ],
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
            child: Row(
              children: [
                Expanded(
                  child: TrText(
                    '共占用 ${formatBytes(stats.totalBytes)} · 图片上限 $imageLabel · 动图上限 $ugoiraLabel',
                    style: ui.caption.copyWith(height: 1.45),
                  ),
                ),
                TextButton(
                  onPressed: stats.totalFiles == 0 || _busy
                      ? null
                      : () => _clear('all'),
                  child: TrText(_busyKind == 'all' ? '清理中…' : '全部清理'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CacheRow extends StatelessWidget {
  const _CacheRow({
    required this.title,
    required this.subtitle,
    required this.bytes,
    required this.busy,
    required this.onClear,
  });

  final String title;
  final String subtitle;
  final int bytes;
  final bool busy;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return TrRow(
      minHeight: 0,
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      spacing: 8,
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
      title: TrText(title, style: TextStyle(fontSize: 14, color: ui.ink)),
      subtitle: TrText(subtitle, style: ui.caption),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TrText(
            formatBytes(bytes),
            style: ui.caption.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 4),
          TextButton(onPressed: onClear, child: TrText(busy ? '清理中…' : '清理')),
        ],
      ),
    );
  }
}

class _UpdateSettingsCard extends StatefulWidget {
  const _UpdateSettingsCard({required this.controller});

  final AppController controller;

  @override
  State<_UpdateSettingsCard> createState() => _UpdateSettingsCardState();
}

class _UpdateSettingsCardState extends State<_UpdateSettingsCard> {
  Future<void> _check() async {
    await widget.controller.checkForUpdates();
    if (!mounted) return;
    final controller = widget.controller;
    if (controller.updateError != null) {
      showTrToast(context, '检查更新失败：${controller.updateError}');
    } else if (controller.updateResult?.hasUpdate == true) {
      showTrToast(context, '发现新版本 ${controller.updateResult!.latestVersion}。');
    } else if (controller.updateResult != null) {
      showTrToast(context, '当前已是最新版本。');
    }
  }

  Future<void> _download() async {
    await widget.controller.downloadUpdate();
    if (!mounted) return;
    final error = widget.controller.updateDownloadError;
    if (error != null) showTrToast(context, error);
    if (mounted &&
        widget.controller.updateExtractError != null &&
        widget.controller.updateExtractError != error) {
      showTrToast(context, widget.controller.updateExtractError!);
    }
  }

  Future<void> _openDownloadedFolder() async {
    final path = widget.controller.downloadedUpdatePath;
    if (path == null) return;
    final opened = await openLocalDirectory(
      File(path).parent.path,
      selectFile: path,
    );
    if (!opened && mounted) {
      showTrToast(context, '无法打开更新包所在文件夹。');
    }
  }

  Future<void> _openExtractedFolder() async {
    final path = widget.controller.extractedUpdatePath;
    if (path == null) return;
    final opened = await openLocalDirectory(path);
    if (!opened && mounted) {
      showTrToast(context, '无法打开解压后的更新文件夹。');
    }
  }

  Future<void> _openUrl(String url) async {
    try {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) showTrToast(context, '无法打开系统浏览器。');
    } catch (_) {
      if (mounted) showTrToast(context, '无法打开系统浏览器。');
    }
  }

  String _formatCheckTime(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final controller = widget.controller;
    final result = controller.updateResult;
    final info = result?.info;
    final checking = controller.updateChecking;
    final downloading = controller.updateDownloading;
    final extracting = controller.updateExtracting;
    final downloadedPath = controller.downloadedUpdatePath;
    final downloadedName = downloadedPath == null
        ? null
        : File(downloadedPath).uri.pathSegments.last;
    final extractedPath = controller.extractedUpdatePath;
    final extractedName = extractedPath == null
        ? null
        : File(extractedPath).uri.pathSegments.last;
    return TrCard(
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TrSwitch(
            '自动下载更新',
            value: controller.autoDownloadUpdates,
            onChanged: controller.setAutoDownloadUpdates,
            subtitle: '发现新版本后自动下载并解压更新包；完成后仍需你手动退出应用并替换文件。',
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TrText(
                  '更新检查频率',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ui.ink,
                  ),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final frequency in UpdateCheckFrequency.values)
                      TagPill(
                        label: frequency.label,
                        dense: true,
                        selected: controller.updateCheckFrequency == frequency,
                        onTap: () =>
                            controller.setUpdateCheckFrequency(frequency),
                      ),
                  ],
                ),
                const SizedBox(height: 11),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TrButton(
                      '检查更新',
                      style: TrButtonStyle.secondary,
                      icon: LucideIcons.refreshCw,
                      loading: checking,
                      onPressed: checking ? null : _check,
                    ),
                    TrText(
                      controller.lastUpdateCheck == null
                          ? '尚未检查过更新'
                          : '上次检查：${_formatCheckTime(controller.lastUpdateCheck!)}',
                      style: ui.caption,
                    ),
                  ],
                ),
                if (controller.updateError != null) ...[
                  const SizedBox(height: 10),
                  TrNotice(
                    '检查更新失败：${controller.updateError}',
                    tone: TrTone.danger,
                  ),
                ],
                if (result != null) ...[
                  const SizedBox(height: 10),
                  if (!result.hasUpdate)
                    TrNotice(
                      '当前已是最新版本 ${result.currentVersion}。',
                      tone: TrTone.success,
                    )
                  else ...[
                    TrNotice(
                      '发现新版本 ${result.latestVersion}（当前 ${result.currentVersion}）。',
                      tone: TrTone.success,
                    ),
                    if (info != null && info.notes.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      TrText(
                        info.notes,
                        style: ui.caption.copyWith(height: 1.55),
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (downloading) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const TrBusy(size: 16),
                          const SizedBox(width: 8),
                          TrText(
                            controller.updateDownloadProgress != null
                                ? '正在下载更新包 ${(controller.updateDownloadProgress! * 100).round()}%'
                                : '正在下载更新包…',
                            style: ui.caption,
                          ),
                        ],
                      ),
                    ],
                    if (extracting) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const TrBusy(size: 16),
                          const SizedBox(width: 8),
                          TrText('正在解压更新包…', style: ui.caption),
                        ],
                      ),
                    ],
                    if (controller.updateDownloadError != null) ...[
                      const SizedBox(height: 8),
                      TrNotice(
                        controller.updateDownloadError!,
                        tone: TrTone.danger,
                      ),
                    ],
                    if (controller.updateExtractError != null) ...[
                      const SizedBox(height: 8),
                      TrNotice(
                        controller.updateExtractError!,
                        tone: TrTone.danger,
                      ),
                    ],
                    if (extractedPath != null) ...[
                      const SizedBox(height: 8),
                      TrNotice(
                        '更新包已下载并自动解压：$extractedName',
                        tone: TrTone.success,
                      ),
                    ] else if (downloadedName != null) ...[
                      const SizedBox(height: 8),
                      TrNotice('更新包已下载：$downloadedName', tone: TrTone.success),
                    ],
                    const SizedBox(height: 11),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (info != null &&
                            info.downloadUrl.isNotEmpty &&
                            downloadedPath == null)
                          TrButton(
                            '下载更新包',
                            style: TrButtonStyle.secondary,
                            icon: LucideIcons.download,
                            loading: downloading,
                            onPressed: checking || downloading || extracting
                                ? null
                                : _download,
                          ),
                        if (extractedPath != null)
                          TrButton(
                            '打开解压后的文件夹',
                            style: TrButtonStyle.secondary,
                            icon: LucideIcons.folderOpen,
                            onPressed: _openExtractedFolder,
                          ),
                        if (downloadedPath != null)
                          TrButton(
                            '打开更新包文件夹',
                            style: TrButtonStyle.secondary,
                            icon: LucideIcons.folderOpen,
                            onPressed: _openDownloadedFolder,
                          ),
                        if (info != null)
                          TrButton(
                            '打开发布页',
                            style: TrButtonStyle.secondary,
                            icon: LucideIcons.externalLink,
                            onPressed: () => _openUrl(info.releaseUrl),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TrText(
                  '更新来源',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ui.ink,
                  ),
                ),
                const SizedBox(height: 4),
                TrText(
                  '只从此 GitHub 仓库的 Release 获取更新，自动选择 Windows ZIP 资产；不再提供自定义更新源。检查与下载使用当前代理。',
                  style: ui.caption.copyWith(height: 1.5),
                ),
                const SizedBox(height: 8),
                TrLink(
                  appUpdateRepository,
                  icon: LucideIcons.externalLink,
                  onTap: () => _openUrl(appUpdateRepositoryUrl),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
