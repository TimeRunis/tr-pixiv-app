import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../core/utils/pixiv_link.dart';
import '../pages/artwork_page.dart';

/// 读取剪贴板里的 pixiv 作品链接并打开。
///
/// [quietIfMissing] 为 true 时，剪贴板没有作品链接不会打扰用户，适合启动时
/// 自动检查；用户主动点击按钮时可设为 false。
Future<bool> openClipboardArtwork(
  BuildContext context, {
  bool quietIfMissing = true,
}) async {
  String? text;
  var failed = false;
  try {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    text = data?.text;
  } catch (_) {
    failed = true;
  }
  if (!context.mounted) return false;
  if (failed) {
    showTrToast(context, '无法读取剪贴板，请检查系统权限后重试。');
    return false;
  }
  final link = parsePixivLink(text);
  if (link == null) {
    if (!quietIfMissing) {
      showTrToast(context, '剪贴板里没有可识别的 pixiv 作品链接。');
    }
    return false;
  }
  showTrToast(context, '已从剪贴板打开 pixiv 作品 ${link.artworkId}');
  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (_) => ArtworkPage(artworkId: link.artworkId),
    ),
  );
  return true;
}
