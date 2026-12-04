import 'dart:io';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:onevault/features/subscriptions/application/ledger_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/gmail/application/gmail_controller.dart';
import 'package:onevault/features/gmail/data/gmail_api.dart';
import 'package:onevault/features/gmail/domain/gmail_models.dart';
import 'package:onevault/features/receipts/application/receipt_import.dart';
import 'package:onevault/features/receipts/data/receipt_files.dart';
import 'package:onevault/features/receipts/data/text_extractor.dart';
import 'package:onevault/features/receipts/domain/receipt.dart';
import 'package:onevault/features/receipts/domain/receipt_extraction.dart';

import '../application/gmail_test.dart'
    show FakeAuthorizer, FakeMailbox, apiMessage;
import '../helpers/test_app.dart';

/// Camera/gallery/document picker returning a prepared JPEG.
class FakePicker implements ReceiptPicker {
  FakePicker(this.dir);
  final Directory dir;
  int calls = 0;

  PickedReceipt _jpeg(ReceiptSource s) {
    calls++;
    final f = File('${dir.path}/pick_$calls.jpg')
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(32, 0)]);
    return PickedReceipt(f, s);
  }

  @override
  Future<PickedReceipt?> camera() async => _jpeg(ReceiptSource.camera);
  @override
  Future<PickedReceipt?> gallery() async => _jpeg(ReceiptSource.gallery);
  @override
  Future<PickedReceipt?> document() async => _jpeg(ReceiptSource.gallery);

  /// What the platform reports as a lost capture at startup.
  LostCapture lost = const NoLostCapture();
  int recoverCalls = 0;

  @override
  Future<LostCapture> recoverLost() async {
    recoverCalls++;
    return lost;
  }
}

class FakeOcr implements ReceiptTextExtractor {
  FakeOcr(this.text);
  String text;
  @override
  Future<ExtractedText> fromImage(File image) async =>
      ExtractedText(text, usedOcr: true);
  @override
  Future<ExtractedText> fromPdf(File pdf) async =>
      ExtractedText(text, usedOcr: false);
}

const netflixReceipt =
    'NETFLIX\nYour receipt\nDate: 06 Sep 2026\nStandard Plan\n'
    'Monthly membership\nTotal: PKR 1,100.00';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('ov_import'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<(TestBackend, FakeOcr)> pumpWithReceipts(
    WidgetTester tester,
    String ocrText,
  ) async {
    setViewport(tester, a16Size);
    final b = await readyBackend();
    final ocr = FakeOcr(ocrText);
    final extra = <Override>[
      receiptPickerProvider.overrideWithValue(FakePicker(tmp)),
      receiptTextExtractorProvider.overrideWithValue(ocr),
      receiptFilesProvider.overrideWithValue(
        ReceiptFiles(baseDir: () async => tmp),
      ),
    ];
    await pumpOneVault(tester, b, extra: extra);
    return (b, ocr);
  }

  /// Real file I/O does not complete inside the fake-async test zone, so the
  /// import runs under runAsync and the UI is pumped afterwards.
  Future<void> scanFromAddSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('nav-add')));
    await settle(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('add-camera')));
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await settle(tester, frames: 20);
  }

  Future<void> tapVisible(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await settle(tester, frames: 5);
    await tester.tap(find.byKey(key));
    await settle(tester);
  }

  testWidgets('scan shows an editable review and saves only the receipt', (
    tester,
  ) async {
    final (b, _) = await pumpWithReceipts(tester, netflixReceipt);
    await scanFromAddSheet(tester);
    expect(find.text('REVIEW RECEIPT'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Netflix'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '1100'), findsOneWidget);
    // Nothing saved yet.
    expect(
      (await b.firestore.collection('users/u1/receipts').get()).docs,
      isEmpty,
    );
    expect(
      (await b.firestore.collection('users/u1/subscriptions').get()).docs,
      isEmpty,
    );

    // User corrects the amount before saving.
    await tester.enterText(find.byKey(const Key('review-amount')), '1200');
    await tapVisible(tester, const Key('review-save'));
    final receipts = await b.firestore.collection('users/u1/receipts').get();
    final saved = receipts.docs.single.data();
    expect(saved['merchant'], 'Netflix');
    expect(saved['amountMinor'], 120000);
    expect(saved['currency'], 'PKR');
    expect(saved['date'], '2026-09-06');
    expect(saved['localFile'], isNotNull);
    // A receipt never silently creates a subscription.
    expect(
      (await b.firestore.collection('users/u1/subscriptions').get()).docs,
      isEmpty,
    );
  });

  testWidgets(
    'create subscription requires confirming the form; receipt is linked',
    (tester) async {
      final (b, _) = await pumpWithReceipts(tester, netflixReceipt);
      await scanFromAddSheet(tester);
      await tapVisible(tester, const Key('review-create-subscription'));
      expect(find.text('REVIEW DETAILS'), findsOneWidget);
      expect(
        (await b.firestore.collection('users/u1/subscriptions').get()).docs,
        isEmpty,
      );

      await tester.tap(find.byKey(const Key('form-save')));
      await settle(tester);
      // Plan was extracted (uncertain), so the user must confirm the check.
      if (find.text('I checked them').evaluate().isNotEmpty) {
        await tester.tap(find.text('I checked them'));
        await settle(tester);
      }
      final subs = await b.firestore.collection('users/u1/subscriptions').get();
      final s = subs.docs.single;
      expect(s.data()['source'], 'receipt');
      expect(s.data()['amountMinor'], 110000);
      final receipt = (await b.firestore.collection('users/u1/receipts').get())
          .docs
          .single
          .data();
      expect(receipt['subscriptionId'], s.id);
      final events = await b.firestore
          .collection('users/u1/subscriptions/${s.id}/events')
          .get();
      expect(events.docs.single.data()['type'], 'imported');
    },
  );

  testWidgets('backing out of the form saves nothing', (tester) async {
    final (b, _) = await pumpWithReceipts(tester, netflixReceipt);
    await scanFromAddSheet(tester);
    await tapVisible(tester, const Key('review-create-subscription'));
    await tester.pageBack();
    await settle(tester);
    expect(
      (await b.firestore.collection('users/u1/subscriptions').get()).docs,
      isEmpty,
    );
    expect(
      (await b.firestore.collection('users/u1/receipts').get()).docs,
      isEmpty,
    );
  });

  testWidgets(
    'discarding the review removes the local file and saves nothing',
    (tester) async {
      final (b, _) = await pumpWithReceipts(tester, netflixReceipt);
      await scanFromAddSheet(tester);
      await tester.pageBack();
      await settle(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Discard'),
        ),
      );
      await settle(tester);
      expect(
        (await b.firestore.collection('users/u1/receipts').get()).docs,
        isEmpty,
      );
      final stored = Directory('${tmp.path}/${ReceiptFiles.folder}');
      expect(stored.existsSync() ? stored.listSync() : const [], isEmpty);
    },
  );

  testWidgets('blurry image warns and missing values are left empty', (
    tester,
  ) async {
    await pumpWithReceipts(tester, '~ ..');
    await scanFromAddSheet(tester);
    expect(find.textContaining('Very little text was found'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Amount'), findsOneWidget);
    await tapVisible(tester, const Key('review-save'));
    expect(find.text('Enter the merchant or service.'), findsOneWidget);
  });

  testWidgets('duplicate receipt is warned about before saving again', (
    tester,
  ) async {
    final (b, _) = await pumpWithReceipts(tester, netflixReceipt);
    await b.firestore
        .collection('users/u1/receipts')
        .add(
          Receipt(
            id: '',
            merchant: 'Netflix',
            amountMinor: 110000,
            currency: 'PKR',
            date: LocalDate.tryParse('2026-09-06')!,
            kind: ReceiptKind.subscription,
            source: ReceiptSource.camera,
          ).toFirestore(),
        );
    await settle(tester, frames: 5);
    await scanFromAddSheet(tester);
    await tapVisible(tester, const Key('review-save'));
    expect(find.text('Receipt already saved?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(
      (await b.firestore.collection('users/u1/receipts').get()).docs,
      hasLength(1),
    );
  });

  testWidgets(
    'price change from a receipt is offered, applied only on confirmation',
    (tester) async {
      final (b, _) = await pumpWithReceipts(
        tester,
        netflixReceipt.replaceAll('1,100.00', '1,250.00'),
      );
      await b.firestore.collection('users/u1/subscriptions').add({
        'serviceName': 'Netflix',
        'serviceId': 'netflix',
        'plan': 'Standard',
        'amountMinor': 110000,
        'currency': 'PKR',
        'interval': 'monthly',
        'startDate': '2026-01-06',
        'firstBillingDate': '2026-01-06',
        'category': 'streaming',
        'status': 'active',
        'archived': false,
        'source': 'manual',
        'pendingDeletion': false,
      });
      await settle(tester, frames: 5);
      await scanFromAddSheet(tester);
      final card = find.byKey(const Key('review-price-change'));
      for (var i = 0; i < 12 && card.evaluate().isEmpty; i++) {
        await tester.drag(
          find.text('DETAILS'),
          const Offset(0, -250),
          warnIfMissed: false,
        );
        await settle(tester, frames: 3);
        if (find.text('DETAILS').evaluate().isEmpty) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -250));
          await settle(tester, frames: 3);
        }
      }
      expect(find.byKey(const Key('review-price-change')), findsOneWidget);
      await tapVisible(tester, const Key('review-update-price'));
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      var doc = (await b.firestore.collection('users/u1/subscriptions').get())
          .docs
          .single;
      expect(doc.data()['amountMinor'], 110000);
      await tapVisible(tester, const Key('review-update-price'));
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Update price'),
        ),
      );
      await settle(tester);
      doc = (await b.firestore.collection('users/u1/subscriptions').get())
          .docs
          .single;
      expect(doc.data()['amountMinor'], 125000);
    },
  );

  group('Gmail', () {
    Future<(TestBackend, FakeMailbox, FakeAuthorizer)> pumpGmail(
      WidgetTester tester,
    ) async {
      setViewport(tester, a16Size);
      final b = await readyBackend();
      final mailbox = FakeMailbox([
        apiMessage(
          'n1',
          from: 'Netflix <info@netflix.com>',
          subject: 'Your receipt',
          body: 'Monthly membership\nDate 06 Sep 2026\nTotal PKR 1,100',
        ),
        apiMessage(
          'a1',
          from: '"Acme Learning" <billing@acme.io>',
          subject: 'Subscription renewed',
          body: 'Amount paid USD 15.00 per month',
        ),
      ]);
      final auth = FakeAuthorizer();
      await pumpOneVault(
        tester,
        b,
        extra: [
          gmailAuthorizerProvider.overrideWithValue(auth),
          httpClientProvider.overrideWithValue(mailbox.client()),
        ],
      );
      return (b, mailbox, auth);
    }

    Future<void> openGmail(WidgetTester tester) async {
      await tester.tap(find.text('SETTINGS'));
      await settle(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings-gmail')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tapVisible(tester, const Key('settings-gmail'));
    }

    testWidgets(
      'explains access, connects only after consent, imports only confirmed items',
      (tester) async {
        final (b, mailbox, auth) = await pumpGmail(tester);
        // Not offered in the Add sheet until connected.
        await tester.tap(find.byKey(const Key('nav-add')));
        await settle(tester);
        expect(find.byKey(const Key('add-gmail')), findsNothing);
        await tester.tapAt(const Offset(200, 80));
        await settle(tester);

        await openGmail(tester);
        expect(
          find.textContaining('Read-only access (gmail.readonly)'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Raw emails are never stored'),
          findsOneWidget,
        );
        await tapVisible(tester, const Key('gmail-connect'));
        // Consent dialog first; cancelling does not authorize.
        await tester.tap(find.text('Cancel'));
        await settle(tester);
        expect(auth.connectCalls, 0);
        await tapVisible(tester, const Key('gmail-connect'));
        await tester.tap(find.text('Continue'));
        await settle(tester);
        expect(auth.connectCalls, 1);
        expect(find.text('Connected'), findsOneWidget);

        await tapVisible(tester, const Key('gmail-scan'));
        await settle(tester, frames: 30);
        expect(find.text('REVIEW IMPORTS'), findsOneWidget);
        expect(
          find.byKey(const Key('gmail-candidate-Netflix')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('gmail-candidate-Acme Learning')),
          findsOneWidget,
        );
        // Nothing imported automatically.
        expect(
          (await b.firestore.collection('users/u1/subscriptions').get()).docs,
          isEmpty,
        );

        // Reject one.
        await tapVisible(tester, const Key('gmail-dismiss-Acme Learning'));
        expect(
          find.byKey(const Key('gmail-candidate-Acme Learning')),
          findsNothing,
        );

        // Confirm the other through the form.
        await tapVisible(tester, const Key('gmail-review-Netflix'));
        expect(find.text('REVIEW DETAILS'), findsOneWidget);
        await tester.tap(find.byKey(const Key('form-save')));
        await settle(tester);
        if (find.text('I checked them').evaluate().isNotEmpty) {
          await tester.tap(find.text('I checked them'));
          await settle(tester);
        }
        final subs = await b.firestore
            .collection('users/u1/subscriptions')
            .get();
        final data = subs.docs.single.data();
        expect(data['serviceName'], 'Netflix');
        expect(data['source'], 'gmail');
        expect(data['sourceRef'], gmailSourceRef('n1'));
        // No raw email content stored anywhere in the record.
        expect(
          data.values.whereType<String>().any(
            (v) => v.contains('Your receipt'),
          ),
          isFalse,
        );
        expect(
          mailbox.requests.where(
            (r) => r.method != 'GET' && r.url.host == 'gmail.googleapis.com',
          ),
          isEmpty,
        );
      },
    );

    testWidgets(
      'a confirmed import is not offered again (duplicate prevention)',
      (tester) async {
        final (b, _, _) = await pumpGmail(tester);
        await b.firestore.collection('users/u1/subscriptions').add({
          'serviceName': 'Netflix',
          'plan': '',
          'amountMinor': 110000,
          'currency': 'PKR',
          'interval': 'monthly',
          'startDate': '2026-09-06',
          'firstBillingDate': '2026-09-06',
          'category': 'streaming',
          'status': 'active',
          'archived': false,
          'source': 'gmail',
          'sourceRef': gmailSourceRef('n1'),
          'pendingDeletion': false,
        });
        await settle(tester, frames: 5);
        await openGmail(tester);
        await tapVisible(tester, const Key('gmail-connect'));
        await tester.tap(find.text('Continue'));
        await settle(tester);
        await tapVisible(tester, const Key('gmail-scan'));
        await settle(tester, frames: 30);
        expect(find.byKey(const Key('gmail-candidate-Netflix')), findsNothing);
        expect(
          find.byKey(const Key('gmail-candidate-Acme Learning')),
          findsOneWidget,
        );
      },
    );
  });

  Future<void> signOutViaSettings(WidgetTester tester) async {
    await tester.tap(find.text('SETTINGS'));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-sign-out')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.byKey(const Key('settings-sign-out')));
    await settle(tester, frames: 5);
    await tester.tap(find.byKey(const Key('settings-sign-out')));
    await settle(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Sign out'),
      ),
    );
    await settle(tester);
  }

  testWidgets(
    'sign-out revokes Gmail while still signed in, clears the device, keeps data',
    (tester) async {
      setViewport(tester, a16Size);
      final b = await readyBackend();
      final auth = FakeAuthorizer()
        ..sessionAlive = () => b.auth.currentUser != null;
      await b.local.setString('gmailEmail', 'me@gmail.com');
      await b.firestore.collection('users/u1/subscriptions').add({
        'serviceName': 'Netflix',
        'plan': '',
        'amountMinor': 110000,
        'currency': 'PKR',
        'interval': 'monthly',
        'startDate': '2026-01-06',
        'firstBillingDate': '2026-01-06',
        'category': 'streaming',
        'status': 'active',
        'archived': false,
        'source': 'manual',
        'pendingDeletion': false,
      });
      await b.firestore.collection('users/u1/receipts').add({
        'merchant': 'Netflix',
        'date': '2026-09-06',
        'kind': 'subscription',
        'source': 'camera',
        'localFile': 'keep.jpg',
      });
      final keep = File('${tmp.path}/${ReceiptFiles.folder}/keep.jpg')
        ..createSync(recursive: true)
        ..writeAsBytesSync([0xFF, 0xD8, 0xFF]);
      await pumpOneVault(
        tester,
        b,
        extra: [
          gmailAuthorizerProvider.overrideWithValue(auth),
          httpClientProvider.overrideWithValue(FakeMailbox([]).client()),
          receiptFilesProvider.overrideWithValue(
            ReceiptFiles(baseDir: () async => tmp),
          ),
        ],
      );
      await signOutViaSettings(tester);
      expect(find.text('Continue with Google'), findsOneWidget);

      // Revoked with a silently obtained token BEFORE the session ended.
      expect(auth.disconnected, ['good']);
      expect(auth.silentWhileSignedIn, [true]);
      // Device state for this account is gone.
      expect(b.local.getString('gmailEmail'), isNull);
      // No user data was deleted by signing out.
      expect(
        (await b.firestore.collection('users/u1/subscriptions').get()).docs,
        hasLength(1),
      );
      expect(
        (await b.firestore.collection('users/u1/receipts').get()).docs,
        hasLength(1),
      );
      expect(keep.existsSync(), isTrue);
    },
  );

  testWidgets('a second user does not inherit Gmail or search state', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final b = await readyBackend();
    final auth = FakeAuthorizer();
    await b.local.setString('gmailEmail', 'user1@gmail.com');
    await b.local.setStringList('gmailDismissed', ['gmail:abc']);
    await pumpOneVault(
      tester,
      b,
      extra: [
        gmailAuthorizerProvider.overrideWithValue(auth),
        httpClientProvider.overrideWithValue(FakeMailbox([]).client()),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    expect(container.read(gmailControllerProvider).email, 'user1@gmail.com');
    container.read(ledgerFilterProvider.notifier).setQuery('netflix');

    await signOutViaSettings(tester);

    // User 2 signs in on the same phone.
    b.auth.mockUser = MockUser(
      uid: 'u2',
      email: 'u2@example.com',
      displayName: 'Second User',
      isEmailVerified: true,
    );
    await b.seedProfile('u2');
    await tester.tap(find.text('Sign in with email'));
    await settle(tester);
    await tester.enterText(
      find.byKey(const Key('login-email')),
      'u2@example.com',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('login-password')),
        matching: find.byType(EditableText),
      ),
      'goodpass1',
    );
    await tester.tap(find.byKey(const Key('login-submit')));
    await settle(tester, frames: 40);
    expect(find.text('HOME'), findsOneWidget);

    final g = container.read(gmailControllerProvider);
    expect(g.connection, GmailConnection.disconnected);
    expect(g.email, isNull);
    expect(g.candidates, isEmpty);
    expect(b.local.getString('gmailEmail'), isNull);
    expect(b.local.getStringList('gmailDismissed'), isNull);
    expect(container.read(ledgerFilterProvider).query, isEmpty);
  });

  test('revoking posts the token to Google', () async {
    final sent = <http.Request>[];
    final result = await GmailApiClient.revoke(
      MockClient((r) async {
        sent.add(r);
        return http.Response('', 200);
      }),
      'tok',
    );
    expect(sent.single.url.toString(), 'https://oauth2.googleapis.com/revoke');
    expect(sent.single.bodyFields['token'], 'tok');
    expect(result, RevokeResult.revoked);
  });
}
