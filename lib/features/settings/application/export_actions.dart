import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../shared/file_sharer.dart';
import '../../analytics/application/report_actions.dart';
import '../../receipts/application/receipt_import.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../../receipts/domain/receipt.dart';
import '../../subscriptions/domain/subscription.dart';
import '../domain/data_export.dart';

class ExportActions {
  ExportActions(this._ref);
  final Ref _ref;

  /// Writes CSV files and opens the share sheet. Returns the files.
  Future<List<File>> exportCsv() async {
    // Riverpod pauses providers nobody listens to, so a bare read of
    // `.future` never completes if the Receipts tab was never opened. Hold
    // listeners open while the data loads.
    final subsListener = _ref.listen(subscriptionsProvider, (_, _) {});
    final receiptsListener = _ref.listen(receiptsProvider, (_, _) {});
    final List<Subscription> subs;
    final List<Receipt> receipts;
    try {
      subs = await _ref
          .read(subscriptionsProvider.future)
          .timeout(const Duration(seconds: 15));
      receipts = await _ref
          .read(receiptsProvider.future)
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const AppException(
        AppErrorCode.unavailable,
        'Your data could not be loaded. Try again.',
      );
    } finally {
      subsListener.close();
      receiptsListener.close();
    }
    final dir = await _ref.read(reportDirectoryProvider)();
    final files = [
      File('${dir.path}/onevault-subscriptions.csv')
        ..writeAsStringSync(DataExport.subscriptionsCsv(subs), flush: true),
      File('${dir.path}/onevault-receipts.csv')
        ..writeAsStringSync(DataExport.receiptsCsv(receipts), flush: true),
    ];
    await _ref
        .read(fileSharerProvider)
        .share(files, subject: 'OneVault data export', mimeType: 'text/csv');
    return files;
  }
}

final exportActionsProvider = Provider<ExportActions>(ExportActions.new);
