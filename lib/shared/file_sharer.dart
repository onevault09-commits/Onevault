import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Port over the system share sheet (reports, data export).
abstract interface class FileSharer {
  /// Shares [files] together in one share sheet.
  Future<void> share(
    List<File> files, {
    required String subject,
    String? mimeType,
  });
}

class SharePlusFileSharer implements FileSharer {
  @override
  Future<void> share(
    List<File> files, {
    required String subject,
    String? mimeType,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [for (final f in files) XFile(f.path, mimeType: mimeType)],
        subject: subject,
      ),
    );
  }
}

final fileSharerProvider = Provider<FileSharer>((ref) => SharePlusFileSharer());
