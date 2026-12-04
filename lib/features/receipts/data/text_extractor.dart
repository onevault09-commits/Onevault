import 'dart:io';
import 'dart:ui' as ui;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/logger.dart';

/// Result of reading text from a receipt file.
class ExtractedText {
  const ExtractedText(this.text, {required this.usedOcr, this.pages = 1});
  final String text;
  final bool usedOcr;
  final int pages;
}

/// Port for on-device text extraction (OCR and PDF text).
abstract interface class ReceiptTextExtractor {
  Future<ExtractedText> fromImage(File image);
  Future<ExtractedText> fromPdf(File pdf);
}

/// ML Kit (Latin script, bundled, on-device) + pdfrx (PDFium).
class OnDeviceTextExtractor implements ReceiptTextExtractor {
  static const _maxPages = 3;

  @override
  Future<ExtractedText> fromImage(File image) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(image.path),
      );
      return ExtractedText(_linesInReadingOrder(result), usedOcr: true);
    } catch (e, st) {
      AppLog.error('ocr', 'text recognition failed', e, st);
      throw const AppException(
        AppErrorCode.validation,
        'Could not read text from this image. Try a sharper, well-lit photo.',
      );
    } finally {
      await recognizer.close();
    }
  }

  /// Text blocks sorted top-to-bottom, then left-to-right, one line each.
  String _linesInReadingOrder(RecognizedText r) {
    final lines = [for (final b in r.blocks) ...b.lines]
      ..sort((a, b) {
        final dy = a.boundingBox.top - b.boundingBox.top;
        if (dy.abs() > 12) return dy.sign.toInt();
        return (a.boundingBox.left - b.boundingBox.left).sign.toInt();
      });
    return lines.map((l) => l.text).join('\n');
  }

  @override
  Future<ExtractedText> fromPdf(File pdf) async {
    await pdfrxFlutterInitialize();
    PdfDocument? doc;
    try {
      doc = await PdfDocument.openFile(
        pdf.path,
        firstAttemptByEmptyPassword: true,
      );
    } catch (e) {
      AppLog.warn('pdf', 'open failed', e);
      throw const AppException(
        AppErrorCode.validation,
        'This PDF could not be opened. It may be damaged or password-protected.',
      );
    }
    try {
      final pages = doc.pages.take(_maxPages).toList();
      final buffer = StringBuffer();
      for (final page in pages) {
        final t = await page.loadText();
        if (t != null) buffer.writeln(t.fullText);
      }
      final text = buffer.toString();
      if (text.replaceAll(RegExp(r'\s'), '').length >= 40) {
        return ExtractedText(text, usedOcr: false, pages: pages.length);
      }
      // Scanned PDF: render pages and run OCR on them.
      final ocr = StringBuffer();
      for (final page in pages.take(2)) {
        final file = await _renderToPng(page);
        if (file == null) continue;
        try {
          ocr.writeln((await fromImage(file)).text);
        } finally {
          await file.delete();
        }
      }
      return ExtractedText(ocr.toString(), usedOcr: true, pages: pages.length);
    } finally {
      await doc.dispose();
    }
  }

  Future<File?> _renderToPng(PdfPage page) async {
    const targetWidth = 1600.0;
    final scale = targetWidth / page.width;
    final img = await page.render(
      fullWidth: targetWidth,
      fullHeight: page.height * scale,
      backgroundColor: 0xFFFFFFFF,
    );
    if (img == null) return null;
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(img.pixels);
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: img.width,
        height: img.height,
        pixelFormat: ui.PixelFormat.bgra8888,
      );
      final codec = await descriptor.instantiateCodec();
      final frame = await codec.getNextFrame();
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();
      if (png == null) return null;
      final dir = await getTemporaryDirectory();
      final f = File(
        '${dir.path}/pdf_page_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await f.writeAsBytes(png.buffer.asUint8List(), flush: true);
      return f;
    } finally {
      img.dispose();
    }
  }
}
