import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../application/receipt_import.dart';
import '../data/receipt_files.dart';

final _localFileProvider = FutureProvider.family<File?, String>(
  (ref, name) => ref.read(receiptFilesProvider).resolve(name),
);

/// Thumbnail of a locally stored receipt; tap images to zoom.
class ReceiptPreview extends ConsumerWidget {
  const ReceiptPreview({
    super.key,
    required this.localFile,
    required this.type,
    this.height = 180,
  });

  final String? localFile;
  final ReceiptFileType? type;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    Widget placeholder(IconData icon, String text) => Container(
      height: height * 0.6,
      decoration: BoxDecoration(
        border: Border.all(color: c.border),
        borderRadius: OvRadius.mdAll,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: c.textSecondary, size: 32),
            const SizedBox(height: OvSpace.sm),
            Text(
              text,
              style: OvType.mono(c.textSecondary, size: 12.5),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
    if (localFile == null) {
      return placeholder(Icons.receipt_long_outlined, 'No file on this phone');
    }
    if (type == ReceiptFileType.pdf || localFile!.endsWith('.pdf')) {
      return placeholder(
        Icons.picture_as_pdf_outlined,
        'PDF stored on this phone',
      );
    }
    final file = ref.watch(_localFileProvider(localFile!));
    return file.when(
      loading: () => SizedBox(height: height),
      error: (_, _) =>
          placeholder(Icons.broken_image_outlined, 'Preview unavailable'),
      data: (f) => f == null
          ? placeholder(Icons.phonelink_erase, 'File not on this phone')
          : Semantics(
              button: true,
              label: 'Receipt image. Double tap to enlarge.',
              child: GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('RECEIPT')),
                      body: InteractiveViewer(
                        maxScale: 5,
                        child: Center(child: Image.file(f)),
                      ),
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: OvRadius.mdAll,
                  child: Container(
                    height: height,
                    color: c.surfaceAlt,
                    alignment: Alignment.center,
                    child: Image.file(
                      f,
                      height: height,
                      cacheHeight:
                          (height * MediaQuery.devicePixelRatioOf(context))
                              .round(),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => placeholder(
                        Icons.broken_image_outlined,
                        'Preview unavailable',
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
