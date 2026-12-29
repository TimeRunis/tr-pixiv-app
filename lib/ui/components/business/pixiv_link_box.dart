import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/utils/pixiv_link.dart';
import '../../pages/artwork_page.dart';

class PixivLinkBox extends StatefulWidget {
  const PixivLinkBox({super.key});

  @override
  State<PixivLinkBox> createState() => _PixivLinkBoxState();
}

class _PixivLinkBoxState extends State<PixivLinkBox> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _open([String? raw]) async {
    final link = parsePixivLink(raw ?? _controller.text);
    if (link == null) {
      setState(() => _error = '没有识别到作品链接，请输入 pixiv 作品链接或纯数字作品 ID。');
      return;
    }
    setState(() => _error = null);
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArtworkPage(artworkId: link.artworkId),
      ),
    );
  }

  Future<void> _readClipboard() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = data?.text?.trim() ?? '';
      if (text.isEmpty) {
        setState(() => _error = '剪贴板里没有文本。');
        return;
      }
      _controller.text = text;
      _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );
      final link = parsePixivLink(text);
      if (link == null) {
        setState(() => _error = '剪贴板里有文本，但没有识别到 pixiv 作品链接。');
        return;
      }
      await _open(link.canonicalUrl);
    } catch (_) {
      if (mounted) {
        setState(() => _error = '读取剪贴板失败，请检查系统权限后重试。');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    return TrCard(
      padding: const EdgeInsets.all(16),
      child: TrColumn(
        padding: EdgeInsets.zero,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            children: [
              Container(
                width: adaptive.componentSize(36),
                height: adaptive.componentSize(36),
                decoration: BoxDecoration(
                  color: context.selectionTint,
                  borderRadius: BorderRadius.circular(
                    adaptive.componentSize(12),
                  ),
                ),
                child: TrIcon(
                  LucideIcons.clipboardPaste,
                  size: 18,
                  color: context.accent,
                ),
              ),
              SizedBox(width: adaptive.space(11)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TrText(
                      '粘贴 pixiv 作品链接',
                      style: TextStyle(
                        color: ui.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: adaptive.space(2)),
                    TrText('支持分享文案、完整链接和作品 ID', style: ui.caption),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.only(top: adaptive.space(7)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TrInput(
                    controller: _controller,
                    hint: 'https://www.pixiv.net/artworks/…',
                    onSubmitted: (_) => _open(),
                    error: _error,
                  ),
                ),
                SizedBox(width: adaptive.space(8)),
                TrButton(
                  '打开',
                  icon: LucideIcons.arrowUpRight,
                  onPressed: _open,
                ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TrButton(
              '读取剪贴板',
              style: TrButtonStyle.secondary,
              icon: LucideIcons.clipboard,
              loading: _busy,
              onPressed: _readClipboard,
            ),
          ),
        ],
      ),
    );
  }
}
