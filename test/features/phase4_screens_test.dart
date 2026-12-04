import 'dart:io';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/core/errors/app_exception.dart';
import 'package:onevault/core/theme/ov_theme.dart';
import 'package:onevault/features/analytics/application/report_actions.dart';
import 'package:onevault/features/assistant/application/assistant_controller.dart';
import 'package:onevault/features/assistant/presentation/cancellation_section.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';
import 'package:onevault/features/authentication/data/auth_repository.dart';
import 'package:onevault/features/settings/application/export_actions.dart';
import 'package:onevault/features/gmail/application/gmail_controller.dart';
import 'package:onevault/shared/file_sharer.dart';
import 'package:onevault/shared/providers.dart';

import '../application/gmail_test.dart' show FakeAuthorizer, FakeMailbox;
import '../domain/phase4_domain_test.dart' show FakeAiClient;
import '../helpers/test_app.dart';

class RecordingSharer implements FileSharer {
  final shared = <List<File>>[];
  @override
  Future<void> share(
    List<File> files, {
    required String subject,
    String? mimeType,
  }) async => shared.add(files);
}

/// Real repository except for the two calls that need Google/Firebase
/// servers in a widget test.
class FakeAuthRepository extends AuthRepository {
  FakeAuthRepository(super.auth, super.google);
  bool reauthFails = false;
  int reauthCalls = 0;
  int loginDeletes = 0;

  @override
  Future<void> reauthenticate({String? password}) async {
    reauthCalls++;
    if (reauthFails) {
      throw const AppException(
        AppErrorCode.invalidCredentials,
        'Incorrect email or password.',
      );
    }
  }

  @override
  Future<void> deleteFirebaseUser() async => loginDeletes++;
}

Map<String, Object?> subDoc(
  String name,
  int amount, {
  String currency = 'PKR',
  String category = 'streaming',
}) => {
  'serviceName': name,
  'serviceId': name == 'Netflix' ? 'netflix' : null,
  'plan': 'Standard',
  'amountMinor': amount,
  'currency': currency,
  'interval': 'monthly',
  'startDate': '2026-01-15',
  'firstBillingDate': '2026-01-15',
  'category': category,
  'status': 'active',
  'archived': false,
  'source': 'manual',
  'pendingDeletion': false,
};

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('ov_p4'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<(TestBackend, RecordingSharer, FakeAiClient)> launch(
    WidgetTester tester, {
    bool aiEnabled = false,
    Size size = a16Size,
    double textScale = 1,
    List<Override> extra = const [],
  }) async {
    setViewport(tester, size, textScale: textScale);
    final b = await readyBackend();
    if (aiEnabled) {
      await b.firestore.doc('users/u1').update({'aiEnabled': true});
    }
    final col = b.firestore.collection('users/u1/subscriptions');
    await col.add(subDoc('Netflix', 110000));
    await col.add(subDoc('Spotify', 34900, category: 'music'));
    await col.add(subDoc('GitHub', 999, currency: 'USD', category: 'software'));
    final sharer = RecordingSharer();
    final ai = FakeAiClient();
    await pumpOneVault(
      tester,
      b,
      extra: [
        fileSharerProvider.overrideWithValue(sharer),
        reportDirectoryProvider.overrideWithValue(() async => tmp),
        aiClientProvider.overrideWithValue(ai),
        gmailAuthorizerProvider.overrideWithValue(FakeAuthorizer()),
        httpClientProvider.overrideWithValue(FakeMailbox([]).client()),
        ...extra,
      ],
    );
    return (b, sharer, ai);
  }

  Future<void> scrollTo(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(f);
    await settle(tester, frames: 5);
  }

  testWidgets('Insights: per-currency figures, scheduled label, breakdown', (
    tester,
  ) async {
    await launch(tester);
    await tester.tap(find.text('INSIGHTS'));
    await settle(tester);
    expect(find.text('TOTAL SPEND'), findsOneWidget);
    expect(find.textContaining('incl. scheduled charges'), findsOneWidget);
    expect(find.textContaining('never converted or combined'), findsOneWidget);
    expect(find.text('Rs 8,694'), findsOneWidget); // 6 months x (1,100 + 349)
    await tester.tap(find.text('USD'));
    await settle(tester);
    expect(find.text(r'$ 59.94'), findsOneWidget); // 6 x 9.99
    await tester.tap(find.text('PKR'));
    await settle(tester);
    await scrollTo(tester, find.byKey(const Key('insights-breakdown')));
    final card = find.byKey(const Key('insights-breakdown'));
    expect(
      find.descendant(of: card, matching: find.text('Streaming')),
      findsOneWidget,
    );
    // 1100 / 1449 = 75.9% -> 76; 349 / 1449 -> 24 (sums to 100).
    expect(
      find.descendant(of: card, matching: find.textContaining('76%')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('24%')),
      findsOneWidget,
    );
  });

  for (final (size, scale, light) in [
    (smallSize, 2.0, false),
    (a16Size, 1.0, true),
    (smallSize, 1.0, true),
  ]) {
    testWidgets('Insights and report fit at $size x$scale light=$light', (
      tester,
    ) async {
      final (b, _, _) = await launch(tester, size: size, textScale: scale);
      if (light) {
        await b.firestore.doc('users/u1').update({'themePreference': 'light'});
        await settle(tester);
        expect(
          Theme.of(tester.element(find.byType(Scaffold).first))
              .extension<OvColors>(),
          OvColors.light,
        );
      }
      await tester.tap(find.text('INSIGHTS'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      // Report screen first (its button is in the Insights header).
      await tester.tap(find.byKey(const Key('insights-report')));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('MONTHLY REPORT'), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      // Then scroll through every Insights section.
      for (var i = 0; i < 6; i++) {
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -400));
        await settle(tester, frames: 5);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('Report: Share PDF writes a real PDF and opens the share sheet', (
    tester,
  ) async {
    final (_, sharer, _) = await launch(tester);
    await tester.tap(find.text('INSIGHTS'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('insights-report')));
    await settle(tester);
    expect(find.byKey(const Key('report-total-PKR')), findsOneWidget);
    expect(find.byKey(const Key('report-total-USD')), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('report-share')));
      for (var i = 0; i < 40 && sharer.shared.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    final file = sharer.shared.single.single;
    expect(file.path, endsWith('.pdf'));
    expect(file.readAsBytesSync().take(4), '%PDF'.codeUnits);
  });

  testWidgets('Export: two CSV files in one share sheet', (tester) async {
    final (_, sharer, _) = await launch(tester);
    // Attach the receipts stream in the test zone (the cold-stream case is
    // covered by the plain async test below).
    await tester.tap(find.text('RECEIPTS'));
    await settle(tester, frames: 5);
    await tester.tap(find.text('SETTINGS'));
    await settle(tester);
    await scrollTo(tester, find.byKey(const Key('settings-export')));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('settings-export')));
      for (var i = 0; i < 20 && sharer.shared.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    final files = sharer.shared.single;
    expect(files.map((f) => f.path.split('/').last), [
      'onevault-subscriptions.csv',
      'onevault-receipts.csv',
    ]);
    expect(
      files.first.readAsStringSync(),
      contains('Netflix,Standard,1100.00,PKR'),
    );
  });

  test('Export works even if the Receipts tab was never opened', () async {
    final b = await readyBackend();
    await b.firestore
        .collection('users/u1/subscriptions')
        .add(subDoc('Netflix', 110000));
    await b.firestore.collection('users/u1/receipts').add({
      'merchant': 'Spotify',
      'amountMinor': 34900,
      'currency': 'PKR',
      'date': '2026-09-10',
      'kind': 'subscription',
      'source': 'camera',
    });
    final sharer = RecordingSharer();
    final container = ProviderContainer(
      overrides: [
        ...b.overrides,
        fileSharerProvider.overrideWithValue(sharer),
        reportDirectoryProvider.overrideWithValue(() async => tmp),
      ],
    );
    addTearDown(container.dispose);
    container.listen(authUserProvider, (_, _) {});
    // Wait for the session; deliberately never listen to receiptsProvider.
    for (var i = 0; i < 50 && container.read(currentUidProvider) == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final files = await container.read(exportActionsProvider).exportCsv();
    expect(sharer.shared.single, files);
    expect(
      files.last.readAsStringSync(),
      contains('Spotify,,349.00,PKR,2026-09-10'),
    );
  });

  testWidgets('Assistant is off by default and sends nothing', (tester) async {
    final (_, _, ai) = await launch(tester);
    await tester.tap(find.byKey(const Key('home-assistant')));
    await settle(tester);
    expect(find.byKey(const Key('assistant-off')), findsOneWidget);
    final input = tester.widget<TextField>(
      find.byKey(const Key('assistant-input')),
    );
    expect(input.enabled, isFalse);
    expect(ai.prompts, isEmpty);
  });

  testWidgets('Turning AI on requires confirming the disclosure', (
    tester,
  ) async {
    final (b, _, _) = await launch(tester);
    await tester.tap(find.text('SETTINGS'));
    await settle(tester);
    await scrollTo(tester, find.byKey(const Key('settings-ai')));
    await tester.tap(find.byKey(const Key('settings-ai')));
    await settle(tester);
    expect(find.textContaining('Never sent'.toUpperCase()), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai-toggle')));
    await settle(tester);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(
      (await b.firestore.doc('users/u1').get()).data()!['aiEnabled'],
      isFalse,
    );
    await tester.tap(find.byKey(const Key('ai-toggle')));
    await settle(tester);
    await tester.tap(find.text('Turn on'));
    await settle(tester);
    expect(
      (await b.firestore.doc('users/u1').get()).data()!['aiEnabled'],
      isTrue,
    );
  });

  testWidgets('Assistant answers are labelled and unverified amounts flagged', (
    tester,
  ) async {
    final (_, _, ai) = await launch(tester, aiEnabled: true);
    ai.answer = 'Netflix is your biggest cost at Rs 1,100.00. Dropping it saves Rs 13,200 a year.';
    await tester.tap(find.byKey(const Key('home-assistant')));
    await settle(tester);
    await tester.enterText(
      find.byKey(const Key('assistant-input')),
      'What costs the most?',
    );
    await tester.tap(find.byKey(const Key('assistant-send')));
    await settle(tester);
    expect(find.text('AI-GENERATED · CHECK IMPORTANT DETAILS'), findsOneWidget);
    expect(find.byKey(const Key('assistant-unverified')), findsOneWidget);
    expect(find.textContaining('Rs 13,200'), findsWidgets);
    expect(ai.prompts.single.$2, contains('Netflix'));
  });

  testWidgets('Cancellation: official link and an editable mail draft', (
    tester,
  ) async {
    final opened = <Uri>[];
    await launch(
      tester,
      extra: [
        urlOpenerProvider.overrideWithValue((uri) async {
          opened.add(uri);
          return true;
        }),
      ],
    );
    await tester.tap(find.text('Netflix'));
    await settle(tester);
    await scrollTo(tester, find.byKey(const Key('cancellation-section')));
    await scrollTo(tester, find.byKey(const Key('cancel-open-official')));
    await tester.tap(find.byKey(const Key('cancel-open-official')));
    await settle(tester);
    expect(opened.single.toString(), 'https://www.netflix.com/cancelplan');

    await scrollTo(tester, find.byKey(const Key('cancel-write-email')));
    await tester.tap(find.byKey(const Key('cancel-write-email')));
    await settle(tester);
    final body = tester.widget<TextField>(find.byKey(const Key('draft-body')));
    expect(body.controller!.text, contains('Netflix'));
    await tester.enterText(
      find.byKey(const Key('draft-to')),
      'help@netflix.example',
    );
    await tester.tap(find.byKey(const Key('draft-open-mail')));
    await settle(tester);
    final mail = opened.last.toString();
    expect(
      mail,
      startsWith('mailto:help@netflix.example?subject=Cancel%20my%20Netflix'),
    );
    expect(
      find.textContaining('OneVault has not sent anything'),
      findsOneWidget,
    );
  });

  group('account deletion', () {
    Future<(TestBackend, FakeAuthRepository)> deletionSetup(
      WidgetTester tester, {
      bool reauthFails = false,
    }) async {
      late FakeAuthRepository repo;
      final (b, _, _) = await launch(
        tester,
        extra: [
          authRepositoryProvider.overrideWith((ref) {
            repo = FakeAuthRepository(
              ref.watch(firebaseAuthProvider),
              GoogleSignIn.instance,
            )..reauthFails = reauthFails;
            return repo;
          }),
        ],
      );
      final subId =
          (await b.firestore.collection('users/u1/subscriptions').get())
              .docs
              .first
              .id;
      await b.firestore.collection('users/u1/subscriptions/$subId/events').add({
        'type': 'created',
      });
      await b.firestore.collection('users/u1/receipts').add({
        'merchant': 'Netflix',
        'date': '2026-09-06',
        'kind': 'subscription',
        'source': 'camera',
      });
      await tester.tap(find.text('SETTINGS'));
      await settle(tester);
      await scrollTo(tester, find.byKey(const Key('settings-delete-account')));
      await tester.tap(find.byKey(const Key('settings-delete-account')));
      await settle(tester);
      return (b, repo);
    }

    testWidgets(
      'requires typing DELETE; failed re-authentication deletes nothing',
      (tester) async {
        final (b, repo) = await deletionSetup(tester, reauthFails: true);
        await tester.tap(find.byKey(const Key('delete-account-confirm')));
        await settle(tester);
        expect(find.text('Type DELETE to confirm.'), findsOneWidget);
        expect(repo.reauthCalls, 0);
        await tester.enterText(
          find.byKey(const Key('delete-type-confirm')),
          'delete',
        );
        await tester.tap(find.byKey(const Key('delete-account-confirm')));
        await settle(tester);
        expect(find.text('Incorrect email or password.'), findsOneWidget);
        expect(
          (await b.firestore.collection('users/u1/subscriptions').get()).docs,
          hasLength(3),
        );
        expect((await b.firestore.doc('users/u1').get()).exists, isTrue);
        expect(repo.loginDeletes, 0);
      },
    );

    testWidgets(
      'deletes every record, history, receipt, profile and device data',
      (tester) async {
        final (b, repo) = await deletionSetup(tester);
        await tester.enterText(
          find.byKey(const Key('delete-type-confirm')),
          'DELETE',
        );
        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('delete-account-confirm')));
          for (var i = 0; i < 40 && repo.loginDeletes == 0; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump();
          }
        });
        await settle(tester);
        expect(repo.reauthCalls, 1);
        expect(repo.loginDeletes, 1);
        expect(
          (await b.firestore.collection('users/u1/subscriptions').get()).docs,
          isEmpty,
        );
        expect(
          (await b.firestore.collection('users/u1/receipts').get()).docs,
          isEmpty,
        );
        expect((await b.firestore.doc('users/u1').get()).exists, isFalse);
        expect(b.notifications.pending, isEmpty);
        expect(b.sessionCache.clears, greaterThanOrEqualTo(1));
      },
    );
  });
}
