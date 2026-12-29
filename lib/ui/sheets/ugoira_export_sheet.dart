import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/ugoira_codec.dart';
import '../../data/ugoira_exporter.dart';
import '../components/business/ugoira_export_panel.dart';

Future<void> showUgoiraExportSheet(
  BuildContext context, {
  required Artwork artwork,
  required UgoiraPackage package,
  required UgoiraExporter exporter,
}) => showDialog<void>(
  context: context,
  builder: (dialogContext) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 548,
        maxHeight: MediaQuery.sizeOf(dialogContext).height - 32,
      ),
      child: UgoiraExportPanel(
        artwork: artwork,
        package: package,
        exporter: exporter,
      ),
    ),
  ),
);
