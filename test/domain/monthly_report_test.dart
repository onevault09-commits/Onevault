import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/analytics/application/report_actions.dart';
import 'package:onevault/features/analytics/data/report_pdf.dart';
import 'package:onevault/features/analytics/domain/monthly_report.dart';
import 'package:onevault/features/subscriptions/domain/billing.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:onevault/shared/file_sharer.dart';

import 'billing_test.dart' show d, sub;

class RecordingSharer implements FileSharer {
  final shared = <(List<File>, String, String?)>[];
  @override
  Future<void> share(
    List<File> files, {
    required String subject,
    String? mimeType,
  }) async => shared.add((files, subject, mimeType));
}

Future<ReportFonts> fonts() async => ReportFonts(
  regular: await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
  medium: await rootBundle.load('assets/fonts/Inter-SemiBold.ttf'),
  mono: await rootBundle.load('assets/fonts/JetBrainsMono-Regular.ttf'),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final ledger = [
    sub(
      id: 'n',
      amount: 110000,
      start: '2026-01-06',
    ).copyWith(serviceName: 'Netflix'),
    sub(
      id: 's',
      amount: 34900,
      start: '2026-01-10',
    ).copyWith(serviceName: 'Spotify'),
    sub(
      id: 'u',
      amount: 999,
      currency: 'USD',
      start: '2026-02-20',
    ).copyWith(serviceName: 'GitHub'),
    sub(
      id: 'x',
      amount: 50000,
      status: SubscriptionStatus.cancelled,
      start: '2026-01-01',
      cancelledOn: '2026-08-15',
    ).copyWith(serviceName: 'Old Gym'),
  ];

  test(
    'report figures equal the ledger\'s charges for that month, per currency',
    () {
      const month = YearMonth(2026, 8);
      final r = MonthlyReport.build(
        ledger,
        month,
        generatedOn: d('2026-09-10'),
        preferredCurrency: 'PKR',
      );
      final expected = Billing.billedInMonth(ledger, month);
      expect(
        r.insights.byCurrency['PKR']!.totalBilledMinor,
        expected['PKR']!.minor,
      );
      expect(
        r.insights.byCurrency['USD']!.totalBilledMinor,
        expected['USD']!.minor,
      );
      expect(r.insights.cancelledInPeriod.single.serviceName, 'Old Gym');
      expect(r.activeSubscriptions.map((s) => s.serviceName), [
        'GitHub',
        'Netflix',
        'Spotify',
      ]);
      expect(r.fileName, 'OneVault-report-2026-08.pdf');
    },
  );

  test('a past month is reported as of its end, not today', () {
    const month = YearMonth(2026, 3);
    final r = MonthlyReport.build(
      ledger,
      month,
      generatedOn: d('2026-09-10'),
      preferredCurrency: 'PKR',
    );
    expect(r.insights.to, d('2026-03-31'));
    expect(
      r.insights.upcoming.every((u) => u.$2.isAfter(d('2026-03-30'))),
      isTrue,
    );
  });

  test('renders a valid multi-section PDF', () async {
    const month = YearMonth(2026, 8);
    final r = MonthlyReport.build(
      ledger,
      month,
      generatedOn: d('2026-09-10'),
      preferredCurrency: 'PKR',
    );
    final bytes = await renderReportPdf(r, await fonts());
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(2000));
    expect(
      String.fromCharCodes(bytes.skip(bytes.length - 8)).contains('%%EOF'),
      isTrue,
    );
  });

  test('a long ledger paginates instead of overflowing', () async {
    final many = [
      for (var i = 0; i < 80; i++)
        sub(id: 'a$i', start: '2026-01-05').copyWith(serviceName: 'Service $i'),
    ];
    final r = MonthlyReport.build(
      many,
      const YearMonth(2026, 8),
      generatedOn: d('2026-09-10'),
      preferredCurrency: 'PKR',
    );
    final bytes = await renderReportPdf(r, await fonts());
    final pages = RegExp(r'/Type\s*/Page[^s]')
        .allMatches(String.fromCharCodes(bytes))
        .length;
    expect(pages, greaterThan(1));
  });

  test('share writes the PDF and hands it to the share sheet', () async {
    final tmp = Directory.systemTemp.createTempSync('ov_report');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final sharer = RecordingSharer();
    final container = ProviderContainer(
      overrides: [
        reportDirectoryProvider.overrideWithValue(() async => tmp),
        fileSharerProvider.overrideWithValue(sharer),
      ],
    );
    addTearDown(container.dispose);
    final r = MonthlyReport.build(
      ledger,
      const YearMonth(2026, 8),
      generatedOn: d('2026-09-10'),
      preferredCurrency: 'PKR',
    );
    await container.read(reportActionsProvider).sharePdf(r);
    final (files, subject, mime) = sharer.shared.single;
    final file = files.single;
    expect(file.path, endsWith('OneVault-report-2026-08.pdf'));
    expect(file.readAsBytesSync().take(4), '%PDF'.codeUnits);
    expect(subject, contains('August 2026'));
    expect(mime, 'application/pdf');
  });
}
