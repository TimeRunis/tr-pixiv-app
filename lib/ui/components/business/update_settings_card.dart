import 'dart:io';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/controllers/app_controller.dart';
import '../../../core/services/app_update.dart';
import '../../../core/services/local_files.dart';
import '../common/tag_pill.dart';

class UpdateSettingsCard extends StatefulWidget {
  const UpdateSettingsCard({super.key, required this.controller});

  final AppController controller;

  @override
  State<UpdateSettingsCard> createState() => _UpdateSettingsCardState();
}

class _UpdateSettingsCardState extends State<UpdateSettingsCard> {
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

  Future<void> _installDownloaded() async {
    await widget.controller.installDownloadedUpdate();
    if (!mounted) return;
    final error = widget.controller.updateDownloadError;
    if (error != null) showTrToast(context, error);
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
    final adaptive = context.trAdaptive;
    final controller = widget.controller;
    final isWindows = defaultTargetPlatform == TargetPlatform.windows;
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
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
      child: TrColumn(
        padding: EdgeInsets.zero,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 0,
        children: [
          if (isWindows || isAndroid) ...[
            TrMenuRow(
              '自动下载更新',
              leading: const TrIcon(LucideIcons.download, size: 18),
              subtitle: TrText(
                isWindows
                    ? '发现新版本后自动下载、替换并重启 Windows 应用。'
                    : '发现新版本后自动下载，并打开 Android 安装程序。',
                style: ui.caption,
              ),
              trailing: Switch(
                value: controller.autoDownloadUpdates,
                onChanged: controller.setAutoDownloadUpdates,
                activeTrackColor: context.accent,
                activeThumbColor: readableOn(context.accent),
              ),
            ),
            const TrDivider(),
          ],
          TrColumn(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 7,
            children: [
              TrText(
                '更新检查频率',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ui.ink,
                ),
              ),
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
              Padding(
                padding: EdgeInsets.only(top: adaptive.space(4)),
                child: Wrap(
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
              ),
              if (controller.updateError != null)
                Padding(
                  padding: EdgeInsets.only(top: adaptive.space(3)),
                  child: TrNotice(
                    '检查更新失败：${controller.updateError}',
                    tone: TrTone.danger,
                  ),
                ),
              if (result != null) ...[
                if (!result.hasUpdate)
                  Padding(
                    padding: EdgeInsets.only(top: adaptive.space(3)),
                    child: TrNotice(
                      '当前已是最新版本 ${result.currentVersion}。',
                      tone: TrTone.success,
                    ),
                  )
                else ...[
                  Padding(
                    padding: EdgeInsets.only(top: adaptive.space(3)),
                    child: TrNotice(
                      '发现新版本 ${result.latestVersion}（当前 ${result.currentVersion}）。',
                      tone: TrTone.success,
                    ),
                  ),
                  if (info != null && info.notes.trim().isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(1)),
                      child: TrText(
                        info.notes,
                        style: ui.caption.copyWith(height: 1.55),
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  if (downloading)
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(3)),
                      child: TrProgress(
                        value: controller.updateDownloadProgress,
                        label: '正在下载更新包',
                      ),
                    ),
                  if (extracting)
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(3)),
                      child: const TrProgress(label: '正在解压更新包'),
                    ),
                  if (controller.updateApplyError != null)
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(1)),
                      child: TrNotice(
                        controller.updateApplyError!,
                        tone: TrTone.danger,
                      ),
                    ),
                  if (controller.updateDownloadError != null)
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(1)),
                      child: TrNotice(
                        controller.updateDownloadError!,
                        tone: TrTone.danger,
                      ),
                    ),
                  if (controller.updateExtractError != null)
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(1)),
                      child: TrNotice(
                        controller.updateExtractError!,
                        tone: TrTone.danger,
                      ),
                    ),
                  if (extractedPath != null)
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(1)),
                      child: TrNotice(
                        '更新包已下载并自动解压：$extractedName',
                        tone: TrTone.success,
                      ),
                    )
                  else if (downloadedName != null)
                    Padding(
                      padding: EdgeInsets.only(top: adaptive.space(1)),
                      child: TrNotice(
                        '更新包已下载：$downloadedName',
                        tone: TrTone.success,
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.only(top: adaptive.space(4)),
                    child: Wrap(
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
                        if (downloadedPath != null && isWindows)
                          TrButton(
                            '打开更新包文件夹',
                            style: TrButtonStyle.secondary,
                            icon: LucideIcons.folderOpen,
                            onPressed: _openDownloadedFolder,
                          ),
                        if (downloadedPath != null && isAndroid)
                          TrButton(
                            controller.updateInstalling ? '正在打开安装程序…' : '安装更新',
                            style: TrButtonStyle.primary,
                            icon: LucideIcons.packageOpen,
                            loading: controller.updateInstalling,
                            onPressed: controller.updateInstalling
                                ? null
                                : _installDownloaded,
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
                  ),
                ],
              ],
            ],
          ),
          const TrDivider(),
          TrColumn(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              TrText(
                '更新来源',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ui.ink,
                ),
              ),
              TrText(
                '更新版本来自此 GitHub Release。Windows 下载 ZIP，Android 按设备架构下载 APK，iOS 从发布页查看安装包。检查与下载使用当前代理。',
                style: ui.caption.copyWith(height: 1.5),
              ),
              Padding(
                padding: EdgeInsets.only(top: adaptive.space(4)),
                child: TrLink(
                  appUpdateRepository,
                  icon: LucideIcons.externalLink,
                  onTap: () => _openUrl(appUpdateRepositoryUrl),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
