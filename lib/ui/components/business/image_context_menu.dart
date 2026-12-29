import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

class ImageContextMenu extends StatelessWidget {
  const ImageContextMenu({
    super.key,
    required this.controller,
    required this.isMobile,
    required this.onCopy,
    required this.onSave,
    required this.onShare,
  });

  final MenuController controller;
  final bool isMobile;
  final VoidCallback onCopy;
  final VoidCallback onSave;
  final VoidCallback onShare;

  static Widget _item({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) => Padding(
    padding: const EdgeInsets.all(4),
    child: MenuItemButton(
      onPressed: onPressed,
      clipBehavior: Clip.antiAlias,
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        minimumSize: const WidgetStatePropertyAll(Size(184, 44)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      child: SizedBox(
        width: 184,
        child: TrRow(
          title: Row(
            spacing: 9,
            children: [
              TrIcon(icon, size: 16),
              TrText(label, autoContrast: false),
            ],
          ),
          minHeight: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          borderRadius: BorderRadius.circular(10),
          backgroundColor: Colors.transparent,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return MenuAnchor(
      controller: controller,
      consumeOutsideTap: true,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(ui.canvas),
        shadowColor: const WidgetStatePropertyAll(Colors.black26),
        elevation: const WidgetStatePropertyAll(4),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            side: BorderSide(color: ui.line),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      menuChildren: [
        if (!isMobile)
          _item(icon: LucideIcons.copy, label: '复制图片', onPressed: onCopy),
        _item(icon: LucideIcons.download, label: '保存图片…', onPressed: onSave),
        _item(icon: LucideIcons.share2, label: '转发图片…', onPressed: onShare),
      ],
      child: const SizedBox.expand(),
    );
  }
}
