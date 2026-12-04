import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/errors/app_exception.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/receipts/data/receipt_files.dart';
import 'package:onevault/features/receipts/domain/receipt.dart';
import 'package:onevault/features/receipts/domain/receipt_extraction.dart';
import 'package:onevault/features/receipts/domain/receipt_filters.dart';

Uint8List bytes(List<int> b) =>
    Uint8List.fromList([...b, ...List.filled(16, 0)]);

Receipt r(
  String merchant,
  String date, {
  int? amount = 100,
  ReceiptKind kind = ReceiptKind.subscription,
}) => Receipt(
  id: merchant + date,
  merchant: merchant,
  amountMinor: amount,
  currency: 'PKR',
  date: LocalDate.tryParse(date)!,
  kind: kind,
  source: ReceiptSource.camera,
);

void main() {
  group('file type detection uses content, not names', () {
    test('supported formats', () {
      expect(
        classifyReceiptFile(bytes([0xFF, 0xD8, 0xFF, 0xE0]), 1000),
        ReceiptFileType.jpeg,
      );
      expect(
        classifyReceiptFile(bytes([0x89, 0x50, 0x4E, 0x47]), 1000),
        ReceiptFileType.png,
      );
      expect(
        classifyReceiptFile(bytes('%PDF-1.7'.codeUnits), 1000),
        ReceiptFileType.pdf,
      );
      expect(
        classifyReceiptFile(
          bytes([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits]),
          1000,
        ),
        ReceiptFileType.webp,
      );
      expect(
        classifyReceiptFile(
          bytes([0, 0, 0, 24, ...'ftypheic'.codeUnits]),
          1000,
        ),
        ReceiptFileType.heic,
      );
    });

    test('unsupported, empty and oversized files are rejected', () {
      expect(
        () => classifyReceiptFile(bytes('PK'.codeUnits), 1000),
        throwsA(isA<AppException>()),
      );
      expect(
        () => classifyReceiptFile(bytes('<html>'.codeUnits), 1000),
        throwsA(isA<AppException>()),
      );
      expect(
        () => classifyReceiptFile(Uint8List(0), 0),
        throwsA(isA<AppException>()),
      );
      expect(
        () => classifyReceiptFile(
          bytes([0xFF, 0xD8, 0xFF]),
          ReceiptFiles.maxBytes + 1,
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('20 MB'),
          ),
        ),
      );
    });

    test('a renamed text file pretending to be a PDF is rejected', () {
      expect(
        () => classifyReceiptFile(bytes('hello world'.codeUnits), 11),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('private storage', () {
    late Directory tmp;
    late ReceiptFiles files;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('ov_receipts');
      files = ReceiptFiles(baseDir: () async => tmp);
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    test('imports, resolves and deletes a valid image', () async {
      final src = File('${tmp.path}/in.jpg')
        ..writeAsBytesSync(bytes([0xFF, 0xD8, 0xFF, 0xE0]));
      final (name, type) = await files.importFile(src);
      expect(type, ReceiptFileType.jpeg);
      expect(name, endsWith('.jpg'));
      expect(await files.resolve(name), isNotNull);
      await files.delete(name);
      expect(await files.resolve(name), isNull);
    });

    test('malformed files are not stored', () async {
      final src = File('${tmp.path}/bad.pdf')
        ..writeAsStringSync('not a pdf at all');
      await expectLater(files.importFile(src), throwsA(isA<AppException>()));
      final dir = Directory('${tmp.path}/${ReceiptFiles.folder}');
      expect(!dir.existsSync() || dir.listSync().isEmpty, isTrue);
    });

    test('path traversal names are refused', () async {
      expect(await files.resolve('../secret'), isNull);
      expect(await files.resolve('a/b.jpg'), isNull);
    });

    test('deleteAll removes every local receipt', () async {
      final src = File('${tmp.path}/in.png')
        ..writeAsBytesSync(bytes([0x89, 0x50, 0x4E, 0x47]));
      await files.importFile(src);
      await files.deleteAll();
      expect(
        Directory('${tmp.path}/${ReceiptFiles.folder}').existsSync(),
        isFalse,
      );
    });
  });

  group('receipt list', () {
    final all = [
      r('Spotify', '2026-09-10'),
      r('Netflix', '2026-09-06'),
      r('GitHub', '2026-08-18'),
      r('K-Electric', '2026-07-02', kind: ReceiptKind.bill),
      r('Store', '2026-07-01', kind: ReceiptKind.document),
    ];

    test('filters by kind and search', () {
      expect(
        filterReceipts(all, kind: ReceiptKind.bill).single.merchant,
        'K-Electric',
      );
      expect(filterReceipts(all, query: 'git').single.merchant, 'GitHub');
      expect(filterReceipts(all), hasLength(5));
    });

    test('groups by month, newest first', () {
      final groups = groupByMonth(filterReceipts(all));
      expect(groups.map((g) => g.$1.toString()), [
        '2026-09',
        '2026-08',
        '2026-07',
      ]);
      expect(groups.first.$2.map((x) => x.merchant), ['Spotify', 'Netflix']);
    });

    test('same merchant, amount and date is a duplicate receipt', () {
      expect(
        isSameReceipt(r('Netflix', '2026-09-06'), r('netflix ', '2026-09-06')),
        isTrue,
      );
      expect(
        isSameReceipt(r('Netflix', '2026-09-06'), r('Netflix', '2026-09-07')),
        isFalse,
      );
      expect(
        isSameReceipt(
          r('Netflix', '2026-09-06'),
          r('Netflix', '2026-09-06', amount: 1),
        ),
        isFalse,
      );
    });

    test('firestore round trip', () {
      final x = r('Netflix', '2026-09-06');
      final back = Receipt.fromFirestore('id', x.toFirestore())!;
      expect(back.date, x.date);
      expect(back.amountMinor, 100);
      expect(back.kind, ReceiptKind.subscription);
    });
  });
}
