import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/local_date.dart';
import '../../../core/utils/logger.dart';
import '../../../shared/file_sharer.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../data/report_pdf.dart';
import '../domain/monthly_report.dart';
import 'insights_providers.dart';

/// Where report files are written (overridable in tests).
final reportDirectoryProvider = Provider<Future<Directory> Function()>(
  (ref) => getTemporaryDirectory,
);

final reportMonthProvider = NotifierProvider<ReportMonthController, YearMonth>(
  ReportMonthController.new,
);

class ReportMonthController extends Notifier<YearMonth> {
  @override
  YearMonth build() => YearMonth.of(ref.watch(todayProvider));
  void set(YearMonth m) => state = m;
}

/// The report for the selected month, from the live ledger.
final monthlyReportProvider = Provider<AsyncValue<MonthlyReport>>((ref) {
  final month = ref.watch(reportMonthProvider);
  final events = ref.watch(ledgerEventsProvider).value ?? const {};
  return ref
      .watch(subscriptionsProvider)
      .whenData(
        (subs) => MonthlyReport.build(
          subs,
          month,
          generatedOn: ref.watch(todayProvider),
          preferredCurrency: ref.watch(preferredCurrencyProvider),
          events: events,
        ),
      );
});

class ReportActions {
  ReportActions(this._ref);
  final Ref _ref;

  Future<ReportFonts> _fonts() async => ReportFonts(
    regular: await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
    medium: await rootBundle.load('assets/fonts/Inter-SemiBold.ttf'),
    mono: await rootBundle.load('assets/fonts/JetBrainsMono-Regular.ttf'),
  );

  /// Writes the PDF for [report] and returns the file.
  Future<File> writePdf(MonthlyReport report) async {
    try {
      final bytes = await renderReportPdf(report, await _fonts());
      final dir = await _ref.read(reportDirectoryProvider)();
      final file = File('${dir.path}/${report.fileName}');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } catch (e, st) {
      AppLog.error('report', 'PDF generation failed', e, st);
      throw const AppException(
        AppErrorCode.unknown,
        'The report could not be created.',
      );
    }
  }

  Future<void> sharePdf(MonthlyReport report) async {
    final file = await writePdf(report);
    await _ref
        .read(fileSharerProvider)
        .share(
          [file],
          subject: 'OneVault report ${report.month.long()}',
          mimeType: 'application/pdf',
        );
  }
}

final reportActionsProvider = Provider<ReportActions>(ReportActions.new);
