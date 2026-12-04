import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../../../core/errors/app_exception.dart';

enum ReceiptFileType {
  jpeg('jpg'),
  png('png'),
  webp('webp'),
  heic('heic'),
  pdf('pdf');

  const ReceiptFileType(this.extension);
  final String extension;

  bool get isImage => this != pdf;
}

/// Identifies a file from its first bytes (not its name) and enforces the
/// size limit. Throws [AppException] with a user-facing message otherwise.
ReceiptFileType classifyReceiptFile(Uint8List header, int size) {
  if (size <= 0 || header.isEmpty) {
    throw const AppException(AppErrorCode.validation, 'The file is empty.');
  }
  if (size > ReceiptFiles.maxBytes) {
    throw const AppException(
      AppErrorCode.validation,
      'The file is larger than 20 MB. Choose a smaller file or a photo.',
    );
  }
  bool starts(List<int> sig, [int offset = 0]) {
    if (header.length < offset + sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (header[offset + i] != sig[i]) return false;
    }
    return true;
  }

  if (starts([0xFF, 0xD8, 0xFF])) return ReceiptFileType.jpeg;
  if (starts([0x89, 0x50, 0x4E, 0x47])) return ReceiptFileType.png;
  if (starts([0x25, 0x50, 0x44, 0x46])) return ReceiptFileType.pdf; // %PDF
  if (starts([0x52, 0x49, 0x46, 0x46]) && starts([0x57, 0x45, 0x42, 0x50], 8)) {
    return ReceiptFileType.webp;
  }
  if (starts([0x66, 0x74, 0x79, 0x70], 4)) {
    final brand = String.fromCharCodes(
      header.sublist(8, header.length < 12 ? header.length : 12),
    );
    if (const {'heic', 'heix', 'mif1', 'msf1', 'hevc'}.contains(brand)) {
      return ReceiptFileType.heic;
    }
  }
  throw const AppException(
    AppErrorCode.validation,
    'Unsupported file. Use a JPEG, PNG, WebP or HEIC photo, or a PDF.',
  );
}

/// Stores receipt files privately on this device. Nothing is uploaded.
class ReceiptFiles {
  ReceiptFiles({Future<Directory> Function()? baseDir})
    : _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  static const maxBytes = 20 * 1024 * 1024;
  static const folder = 'receipts';

  final Future<Directory> Function() _baseDir;

  Future<Directory> _dir() async {
    final d = Directory('${(await _baseDir()).path}/$folder');
    if (!d.existsSync()) await d.create(recursive: true);
    return d;
  }

  /// Validates and copies [source] into private storage. Returns the
  /// relative name and the detected type.
  Future<(String, ReceiptFileType)> importFile(File source) async {
    if (!source.existsSync()) {
      throw const AppException(
        AppErrorCode.notFound,
        'The file could not be read.',
      );
    }
    final size = await source.length();
    final raf = await source.open();
    late final Uint8List header;
    try {
      header = await raf.read(16);
    } finally {
      await raf.close();
    }
    final type = classifyReceiptFile(header, size);
    final name = '${DateTime.now().microsecondsSinceEpoch}.${type.extension}';
    await source.copy('${(await _dir()).path}/$name');
    return (name, type);
  }

  Future<File?> resolve(String? name) async {
    if (name == null || name.contains('/') || name.contains('..')) return null;
    final f = File('${(await _dir()).path}/$name');
    return f.existsSync() ? f : null;
  }

  Future<void> delete(String? name) async {
    final f = await resolve(name);
    if (f != null) await f.delete();
  }

  /// Removes all local receipt files (account deletion / sign-out cleanup).
  Future<void> deleteAll() async {
    final d = Directory('${(await _baseDir()).path}/$folder');
    if (d.existsSync()) await d.delete(recursive: true);
  }
}
