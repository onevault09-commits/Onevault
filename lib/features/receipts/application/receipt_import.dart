import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/logger.dart';
import '../../../shared/providers.dart';
import '../../authentication/application/auth_providers.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../../subscriptions/data/subscription_repository.dart';
import '../../subscriptions/domain/detection.dart';
import '../../subscriptions/domain/subscription.dart';
import '../data/receipt_files.dart';
import '../data/receipt_repository.dart';
import '../data/text_extractor.dart';
import '../domain/receipt.dart';
import '../domain/receipt_extraction.dart';
import '../domain/receipt_parser.dart';

/// A file chosen by the user, before validation.
class PickedReceipt {
  const PickedReceipt(this.file, this.source);
  final File file;
  final ReceiptSource source;
}

/// Result of asking Android for a camera/gallery result that was lost
/// because the system closed OneVault while the camera app was open.
sealed class LostCapture {
  const LostCapture();
}

/// Nothing was lost.
class NoLostCapture extends LostCapture {
  const NoLostCapture();
}

class LostCaptureFound extends LostCapture {
  const LostCaptureFound(this.picked);
  final PickedReceipt picked;
}

class LostCaptureError extends LostCapture {
  const LostCaptureError(this.message);
  final String message;
}

/// Port over the camera, gallery and document pickers.
abstract interface class ReceiptPicker {
  Future<PickedReceipt?> camera();
  Future<PickedReceipt?> gallery();

  /// Image or PDF from the device's files.
  Future<PickedReceipt?> document();

  /// Recovers a photo whose result was lost when Android destroyed the app
  /// during capture. The platform returns it at most once.
  Future<LostCapture> recoverLost();
}

/// image_picker (system camera intent, no CAMERA permission needed) and
/// file_selector (system document picker).
class PlatformReceiptPicker implements ReceiptPicker {
  final _images = ImagePicker();

  @override
  Future<PickedReceipt?> camera() async {
    final x = await _images.pickImage(
      source: ImageSource.camera,
      maxWidth: 2400,
      maxHeight: 2400,
      imageQuality: 88,
      requestFullMetadata: false,
    );
    return x == null ? null : PickedReceipt(File(x.path), ReceiptSource.camera);
  }

  @override
  Future<PickedReceipt?> gallery() async {
    final x = await _images.pickImage(
      source: ImageSource.gallery,
      maxWidth: 2400,
      maxHeight: 2400,
      imageQuality: 88,
      requestFullMetadata: false,
    );
    return x == null
        ? null
        : PickedReceipt(File(x.path), ReceiptSource.gallery);
  }

  @override
  Future<LostCapture> recoverLost() async {
    final LostDataResponse r;
    try {
      r = await _images.retrieveLostData();
    } on MissingPluginException {
      return const NoLostCapture(); // platform without lost-data support
    } on UnimplementedError {
      return const NoLostCapture();
    } catch (e, st) {
      AppLog.error('receipts', 'retrieveLostData failed', e, st);
      return const LostCaptureError('Your last photo could not be recovered.');
    }
    if (r.isEmpty) return const NoLostCapture();
    if (r.exception != null) {
      AppLog.warn(
        'receipts',
        'lost capture had an error (${r.exception!.code})',
      );
      return const LostCaptureError('Your last photo could not be recovered.');
    }
    if (r.type == RetrieveType.video) return const NoLostCapture();
    final file = r.file ?? r.files?.firstOrNull;
    if (file == null) return const NoLostCapture();
    return LostCaptureFound(
      PickedReceipt(File(file.path), ReceiptSource.camera),
    );
  }

  @override
  Future<PickedReceipt?> document() async {
    final x = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Receipts',
          extensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic'],
          mimeTypes: [
            'application/pdf',
            'image/jpeg',
            'image/png',
            'image/webp',
            'image/heic',
          ],
        ),
      ],
    );
    if (x == null) return null;
    final isPdf =
        x.name.toLowerCase().endsWith('.pdf') ||
        x.mimeType == 'application/pdf';
    return PickedReceipt(
      File(x.path),
      isPdf ? ReceiptSource.pdf : ReceiptSource.gallery,
    );
  }
}

/// A processed file awaiting the user's review. Nothing is in Firestore yet.
class ReceiptImport {
  const ReceiptImport({
    required this.localFile,
    required this.type,
    required this.source,
    required this.extraction,
    required this.usedOcr,
    this.rawText = '',
  });

  /// Recognised text, kept in memory only for the optional "Ask AI" check.
  /// Never saved.
  final String rawText;

  /// Private file name under the app's receipts folder.
  final String localFile;
  final ReceiptFileType type;
  final ReceiptSource source;
  final ReceiptExtraction extraction;
  final bool usedOcr;

  /// Plain-language quality warnings for the review screen.
  List<String> get warnings => [
    if (extraction.looksUnreadable)
      type.isImage
          ? 'Very little text was found. The photo may be blurry, dark or cropped — '
                'retake it or enter the details yourself.'
          : 'This PDF has very little readable text. Enter the details yourself.',
    if (!extraction.looksUnreadable && extraction.amountMinor.isMissing)
      'No amount was found.',
    if (extraction.amountCandidates.length > 1 &&
        !extraction.amountMinor.isCertain)
      'Several amounts were found. Check that the right one is selected.',
  ];
}

final receiptPickerProvider = Provider<ReceiptPicker>(
  (ref) => PlatformReceiptPicker(),
);
final receiptFilesProvider = Provider<ReceiptFiles>((ref) => ReceiptFiles());
final receiptTextExtractorProvider = Provider<ReceiptTextExtractor>(
  (ref) => OnDeviceTextExtractor(),
);
final receiptRepositoryProvider = Provider<ReceiptRepository>(
  (ref) => ReceiptRepository(ref.watch(firestoreProvider)),
);

final receiptsProvider = StreamProvider<List<Receipt>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(receiptRepositoryProvider).watchAll(uid);
}, retry: noAutomaticRetry);

/// Receipt use cases.
class ReceiptActions {
  ReceiptActions(this._ref);
  final Ref _ref;

  String get _uid {
    final uid = _ref.read(currentUidProvider);
    if (uid == null) {
      throw const AppException(
        AppErrorCode.permissionDenied,
        'You are signed out.',
      );
    }
    return uid;
  }

  Future<PickedReceipt?> pick(ReceiptSource source) async {
    final picker = _ref.read(receiptPickerProvider);
    try {
      return switch (source) {
        ReceiptSource.camera => await picker.camera(),
        ReceiptSource.gallery => await picker.gallery(),
        _ => await picker.document(),
      };
    } catch (e, st) {
      AppLog.error('receipts', 'picker failed', e, st);
      throw const AppException(
        AppErrorCode.unavailable,
        'Could not open the camera or file picker on this device.',
      );
    }
  }

  /// Validates, stores locally, reads text and parses. Does not save any
  /// record: the result goes to the review screen.
  Future<ReceiptImport> process(PickedReceipt picked) async {
    final files = _ref.read(receiptFilesProvider);
    final (name, type) = await files.importFile(picked.file);
    try {
      final stored = (await files.resolve(name))!;
      final extractor = _ref.read(receiptTextExtractorProvider);
      final text = type == ReceiptFileType.pdf
          ? await extractor.fromPdf(stored)
          : await extractor.fromImage(stored);
      final extraction = ReceiptParser.parse(
        text.text,
        hints: ParseHints(
          preferredCurrency: _ref.read(preferredCurrencyProvider),
          today: _ref.read(todayProvider),
        ),
      );
      return ReceiptImport(
        localFile: name,
        type: type,
        source: type == ReceiptFileType.pdf ? ReceiptSource.pdf : picked.source,
        extraction: extraction,
        usedOcr: text.usedOcr,
        rawText: text.text,
      );
    } catch (e) {
      await files.delete(name);
      rethrow;
    }
  }

  /// Discards a reviewed import the user did not save.
  Future<void> discard(ReceiptImport import) =>
      _ref.read(receiptFilesProvider).delete(import.localFile);

  /// Receipts already saved that look identical to [r].
  List<Receipt> duplicatesOf(Receipt r) =>
      (_ref.read(receiptsProvider).value ?? const <Receipt>[])
          .where((e) => isSameReceipt(e, r))
          .toList();

  /// Existing subscriptions for the same service (to link or compare).
  List<Subscription> matchingSubscriptions(String merchant, String? serviceId) {
    final probe = Subscription(
      id: '',
      serviceName: merchant,
      serviceId: serviceId,
      amountMinor: 0,
      currency: 'XXX',
      interval: BillingInterval.monthly,
      startDate: _ref.read(todayProvider),
      firstBillingDate: _ref.read(todayProvider),
      category: SubscriptionCategory.other,
      status: SubscriptionStatus.active,
    );
    return findPossibleDuplicates(
      probe,
      _ref.read(subscriptionsProvider).value ?? const [],
    ).map((m) => m.existing).toList();
  }

  Future<(String, WriteResult)> save(Receipt r) =>
      _ref.read(receiptRepositoryProvider).create(_uid, r);

  Future<void> delete(Receipt r) async {
    await _ref.read(receiptRepositoryProvider).delete(_uid, r.id);
    await _ref.read(receiptFilesProvider).delete(r.localFile);
  }
}

final receiptActionsProvider = Provider<ReceiptActions>(ReceiptActions.new);
