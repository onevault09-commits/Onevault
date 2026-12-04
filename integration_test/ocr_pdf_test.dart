// On-device check that the real ML Kit OCR and PDFium text extraction work
// on Android, feeding the rule-based parser. Run on an emulator or device:
//   flutter test integration_test/ocr_pdf_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/core/errors/app_exception.dart';
import 'package:onevault/features/receipts/data/receipt_files.dart';
import 'package:onevault/features/receipts/data/text_extractor.dart';
import 'package:onevault/features/receipts/domain/receipt_parser.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:path_provider/path_provider.dart';

/// Draws a clean receipt as a PNG, like a well-lit photo.
Future<File> drawReceipt(List<String> lines, {double blur = 0}) async {
  final recorder = ui.PictureRecorder();
  const w = 900.0;
  final h = 120.0 + lines.length * 70;
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  var y = 60.0;
  for (final line in lines) {
    final tp = TextPainter(
      text: TextSpan(
        text: line,
        style: TextStyle(
          color: blur > 0 ? null : const Color(0xFF000000),
          fontSize: 40,
          foreground: blur > 0
              ? (Paint()
                  ..color = const Color(0xFF000000)
                  ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur))
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: w - 80);
    tp.paint(canvas, Offset(40, y));
    y += 70;
  }
  final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  final dir = await getTemporaryDirectory();
  final f = File(
    '${dir.path}/receipt_${DateTime.now().microsecondsSinceEpoch}.png',
  );
  await f.writeAsBytes(png!.buffer.asUint8List());
  return f;
}

/// Minimal valid single-page PDF with real text objects.
Future<File> writeTextPdf(List<String> lines) async {
  final content = StringBuffer('BT /F1 14 Tf 50 780 Td 18 TL\n');
  for (final l in lines) {
    content.writeln(
      '(${l.replaceAll('(', r'\(').replaceAll(')', r'\)')}) Tj T*',
    );
  }
  content.write('ET');
  final stream = content.toString();
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 842] /Contents 4 0 R '
        '/Resources << /Font << /F1 5 0 R >> >> >>',
    '<< /Length ${stream.length} >>\nstream\n$stream\nendstream',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(out.length);
    out.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    out.write('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  out.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n',
  );
  final dir = await getTemporaryDirectory();
  final f = File(
    '${dir.path}/receipt_${DateTime.now().microsecondsSinceEpoch}.pdf',
  );
  await f.writeAsString(out.toString());
  return f;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final extractor = OnDeviceTextExtractor();

  testWidgets('ML Kit reads a clear receipt photo', (tester) async {
    final img = await drawReceipt([
      'NETFLIX',
      'Date: 06 Sep 2026',
      'Standard Plan',
      'Monthly membership',
      'Total: PKR 1,100.00',
    ]);
    final text = await extractor.fromImage(img);
    expect(text.usedOcr, isTrue);
    final x = ReceiptParser.parse(text.text);
    expect(x.merchant.value, 'Netflix');
    expect(x.amountMinor.value, 110000);
    expect(x.currency.value, 'PKR');
    expect(x.interval.value, BillingInterval.monthly);
    expect(x.transactionDate.value?.toIso(), '2026-09-06');
  });

  testWidgets('a heavily blurred photo is flagged, not trusted', (
    tester,
  ) async {
    final img = await drawReceipt([
      'Total: PKR 1,100.00',
      'Date: 06 Sep 2026',
    ], blur: 14);
    final text = await extractor.fromImage(img);
    final x = ReceiptParser.parse(text.text);
    // Either nothing readable, or nothing certain.
    expect(
      x.looksUnreadable || !x.amountMinor.isCertain,
      isTrue,
      reason: 'OCR text was: ${text.text}',
    );
  });

  testWidgets('PDFium extracts text from a text PDF', (tester) async {
    final pdf = await writeTextPdf([
      'Adobe Creative Cloud',
      'Invoice date: 26 Jul 2026',
      'Photography Plan (annual)',
      'Total: USD 119.88',
    ]);
    final text = await extractor.fromPdf(pdf);
    expect(text.usedOcr, isFalse);
    final x = ReceiptParser.parse(text.text);
    expect(x.serviceId, 'adobe-creative-cloud');
    expect(x.amountMinor.value, 11988);
    expect(x.currency.value, 'USD');
    expect(x.interval.value, BillingInterval.yearly);
  });

  testWidgets('malformed PDF fails safely with a clear message', (
    tester,
  ) async {
    final dir = await getTemporaryDirectory();
    final bad = File('${dir.path}/broken.pdf')
      ..writeAsStringSync('%PDF-1.4\nthis is not really a pdf');
    await expectLater(
      extractor.fromPdf(bad),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          contains('could not be opened'),
        ),
      ),
    );
  });

  testWidgets('unsupported files are rejected before processing', (
    tester,
  ) async {
    final dir = await getTemporaryDirectory();
    final files = ReceiptFiles(baseDir: () async => dir);
    final txt = File('${dir.path}/notes.pdf')
      ..writeAsStringSync('plain text renamed to .pdf');
    await expectLater(files.importFile(txt), throwsA(isA<AppException>()));
  });
}
