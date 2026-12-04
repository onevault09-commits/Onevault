import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../gmail/presentation/gmail_add_item.dart';
import '../../receipts/domain/receipt.dart';
import '../../receipts/presentation/receipt_capture.dart';
import 'add_action_sheet.dart';

/// Additional Add-sheet entries from other features.
List<AddSheetItem> addSheetExtraItems(BuildContext context, WidgetRef ref) => [
  AddSheetItem(
    key: const Key('add-camera'),
    icon: Icons.photo_camera_outlined,
    title: 'Scan a receipt',
    subtitle: 'Camera · read on this phone',
    onSelected: (c) => startReceiptImport(c, ReceiptSource.camera),
  ),
  AddSheetItem(
    key: const Key('add-gallery'),
    icon: Icons.photo_library_outlined,
    title: 'Receipt from photos',
    subtitle: 'Pick an existing image',
    onSelected: (c) => startReceiptImport(c, ReceiptSource.gallery),
  ),
  AddSheetItem(
    key: const Key('add-upload'),
    icon: Icons.upload_file_outlined,
    title: 'Upload image or PDF',
    subtitle: 'From your files',
    onSelected: (c) => startReceiptImport(c, ReceiptSource.pdf),
  ),
  ...gmailAddItems(context, ref),
];
