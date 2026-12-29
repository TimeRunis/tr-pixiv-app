import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app.dart';
import '../../core/controllers/app_controller.dart';
import '../../core/services/app_update.dart';
import '../components/business/account_card.dart';
import '../components/business/cache_settings_card.dart';
import '../components/business/image_quality_setting_card.dart';
import '../components/business/login_webview.dart';
import '../components/business/proxy_setting_field.dart';
import '../components/business/update_settings_card.dart';
import '../components/common/adaptive_tab_padding.dart';
import '../components/common/menu_action_row.dart';
import '../components/common/section_header.dart';
import '../components/common/settings_fold.dart';
import '../sheets/login_sheet.dart';
import '../shell/open_link.dart';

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
      await clearPixivWebCookies();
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
        final adaptive = context.trAdaptive;
        final baseSide = width < 640 ? 16.0 : 28.0;
        final side = math.max(baseSide, (width - 880) / 2);
        return TrFastScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                side,
                adaptive.space(26),
                side,
                adaptive.space(38) + MediaQuery.paddingOf(context).bottom,
              ),
              sliver: SliverToBoxAdapter(
                child: TrColumn(
                  padding: EdgeInsets.zero,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    TrText(
                      '设置',
                      style: ui.heading.copyWith(
                        fontSize: 30,
                        letterSpacing: -0.9,
                      ),
                    ),
                    TrText(
                      '管理 pixiv 账号、内容偏好与本地浏览数据。',
                      style: ui.caption.copyWith(fontSize: 13.5, height: 1.5),
                    ),
                    if (controller.credentialWarning != null)
                      Padding(
                        padding: EdgeInsets.only(top: adaptive.space(18)),
                        child: TrNotice(
                          controller.credentialWarning!,
                          tone: TrTone.danger,
                        ),
                      ),
                    Padding(
                      padding: EdgeInsets.only(
                        top: controller.credentialWarning != null
                            ? adaptive.space(10)
                            : adaptive.space(18),
                      ),
                      child: const SectionHeader(
                        title: 'pixiv 账号',
                        subtitle: '登录后可解锁完整搜索和 R-18 分级筛选',
                        icon: LucideIcons.circleUserRound,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(6)),
                      child: AccountCard(
                        controller: controller,
                        onLogin: () => _login(context),
                        onManualLogin: () => _manualLogin(context),
                        onSignOut: () => _signOut(context, controller),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(20)),
                      child: const SectionHeader(
                        title: '外观',
                        subtitle: '主题与默认图片画质',
                        icon: LucideIcons.sun,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(6)),
                      child: TrCard(
                        padding: const EdgeInsets.all(8),
                        child: TrTabs(
                          const ['跟随系统', '浅色', '深色'],
                          _themeIndex(controller.themeMode),
                          (index) =>
                              controller.setThemeMode(ThemeMode.values[index]),
                          tabPaddingBuilder: adaptiveTabPadding,
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(6)),
                      child: ImageQualitySettingCard(controller: controller),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(20)),
                      child: SettingsFold(
                        title: '浏览与链接',
                        subtitle: '让 pixiv 链接更快地变成正在看的作品',
                        expanded: _isExpanded('browse'),
                        onToggle: () => _toggleSection('browse'),
                        child: TrCard(
                          padding: const EdgeInsets.all(6),
                          child: TrColumn(
                            padding: EdgeInsets.zero,
                            spacing: 0,
                            children: [
                              TrMenuRow(
                                '启动时读取剪贴板中的 pixiv 链接',
                                leading: const TrIcon(
                                  LucideIcons.clipboardPaste,
                                  size: 18,
                                ),
                                subtitle: TrText(
                                  '打开应用时识别剪贴板里的作品链接并自动打开；只读取文本，不会上传。',
                                  style: ui.caption,
                                ),
                                trailing: Switch(
                                  value: controller.readClipboardOnLaunch,
                                  onChanged:
                                      controller.setReadClipboardOnLaunch,
                                  activeTrackColor: context.accent,
                                  activeThumbColor: readableOn(context.accent),
                                ),
                              ),
                              const TrDivider(),
                              TrMenuRow(
                                '立即读取剪贴板',
                                leading: const TrIcon(
                                  LucideIcons.clipboardPaste,
                                  size: 18,
                                ),
                                subtitle: TrText(
                                  '支持作品链接、分享文案和纯数字作品 ID。',
                                  style: ui.caption,
                                ),
                                trailing: TrButton(
                                  '读取',
                                  style: TrButtonStyle.secondary,
                                  icon: LucideIcons.clipboardPaste,
                                  onPressed: () => openClipboardArtwork(
                                    context,
                                    quietIfMissing: false,
                                  ),
                                ),
                              ),
                              const TrDivider(),
                              ProxySettingField(controller: controller),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(10)),
                      child: SettingsFold(
                        title: '缓存',
                        subtitle: '缓存文件夹与大小上限均可自定义；默认不限制大小，超出上限时清理最久未使用的文件',
                        expanded: _isExpanded('cache'),
                        onToggle: () => _toggleSection('cache'),
                        child: CacheSettingsCard(controller: controller),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(10)),
                      child: SettingsFold(
                        title: '本地数据',
                        subtitle: '浏览记录与搜索历史只保存在这台设备上',
                        expanded: _isExpanded('data'),
                        onToggle: () => _toggleSection('data'),
                        child: TrCard(
                          padding: const EdgeInsets.all(6),
                          child: TrColumn(
                            padding: EdgeInsets.zero,
                            spacing: 0,
                            children: [
                              MenuActionRow(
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
                              const TrDivider(),
                              MenuActionRow(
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
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(10)),
                      child: SettingsFold(
                        title: '更新',
                        subtitle: '检查新版本、自动下载更新包，并选择更新检查频率',
                        expanded: _isExpanded('update'),
                        onToggle: () => _toggleSection('update'),
                        child: UpdateSettingsCard(controller: controller),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(10)),
                      child: SettingsFold(
                        title: '关于',
                        subtitle: '一个专注浏览、搜索与动图导出的第三方客户端',
                        expanded: _isExpanded('about'),
                        onToggle: () => _toggleSection('about'),
                        child: TrCard(
                          padding: const EdgeInsets.all(18),
                          child: TrColumn(
                            padding: EdgeInsets.zero,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 4,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: adaptive.componentSize(42),
                                    height: adaptive.componentSize(42),
                                    decoration: BoxDecoration(
                                      color: context.accent,
                                      borderRadius: BorderRadius.circular(
                                        adaptive.componentSize(13),
                                      ),
                                    ),
                                    child: TrIcon(
                                      LucideIcons.sparkles,
                                      size: 21,
                                      color: readableOn(context.accent),
                                    ),
                                  ),
                                  SizedBox(width: adaptive.space(12)),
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
                                        SizedBox(height: adaptive.space(3)),
                                        TrText(
                                          '版本 $appVersion · 第三方非官方客户端',
                                          style: ui.caption,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              Padding(
                                padding: EdgeInsets.only(
                                  top: adaptive.space(10),
                                ),
                                child: TrText(
                                  '界面使用本地 tr_flutter_ui 组件库。浏览与搜索通过 pixiv 网页端接口完成；账号会话只保存在系统安全存储中，并仅发送给 pixiv.net。',
                                  style: ui.caption.copyWith(
                                    fontSize: 13,
                                    height: 1.65,
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.only(
                                  top: adaptive.space(6),
                                ),
                                child: Wrap(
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
                              ),
                              TrText(
                                '本应用与 pixiv 株式会社无关联。作品与角色版权归原作者及权利方所有，请遵守创作者的发布规则，不要将作品用于未经许可的商业用途。',
                                style: ui.caption.copyWith(height: 1.6),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(12)),
                      child: Center(
                        child: TrText('TR Pixiv · 专注于发现与欣赏', style: ui.caption),
                      ),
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
