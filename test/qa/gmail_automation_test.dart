// End-to-end Gmail import and subscription automation through the real UI,
// with a fake Gmail backend (HTTP) and fake authorization. Real Gmail and
// Google OAuth are not exercised here (see docs/GMAIL_SETUP.md).
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/features/gmail/application/gmail_controller.dart';
import 'package:onevault/features/gmail/domain/gmail_models.dart';
import 'package:onevault/features/reminders/domain/reminder_plan.dart';

import '../application/gmail_test.dart'
    show FakeAuthorizer, FakeMailbox, apiMessage;
import '../helpers/test_app.dart';

Future<void> _tapVisible(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await settle(tester);
  await tester.tap(find.byKey(key));
  await settle(tester);
}

Future<void> _openGmail(WidgetTester tester) async {
  await tester.tap(find.text('SETTINGS'));
  await settle(tester);
  final row = find.byKey(const Key('settings-gmail'));
  final list = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  for (var i = 0; i < 20 && row.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(list.first, const Offset(0, -300), warnIfMissed: false);
    await settle(tester, frames: 3);
  }
  await _tapVisible(tester, const Key('settings-gmail'));
}

Future<void> _scan(WidgetTester tester) async {
  await _tapVisible(tester, const Key('gmail-scan'));
  await settle(tester, frames: 30);
}

Future<void> _importViaForm(WidgetTester tester, String merchant) async {
  await _tapVisible(tester, Key('gmail-review-$merchant'));
  expect(find.text('REVIEW DETAILS'), findsOneWidget);
  await tester.tap(find.byKey(const Key('form-save')));
  await settle(tester);
  if (find.text('I checked them').evaluate().isNotEmpty) {
    await tester.tap(find.text('I checked them'));
    await settle(tester);
  }
  // First save on a new account: the optional reminders permission prompt.
  if (find.text('Get renewal reminders?').evaluate().isNotEmpty) {
    await tester.tap(find.text('Allow'));
    await settle(tester);
  }
  // Saved: the new subscription's detail opens; Back returns to the queue.
  expect(find.text('SUBSCRIPTION'), findsOneWidget);
  await tester.pageBack();
  await settle(tester);
  expect(find.text('REVIEW IMPORTS'), findsOneWidget);
}

/// Lets the reminder coordinator's debounce run.
Future<void> _syncReminders(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await settle(tester);
}

void main() {
  FakeMailbox mailbox() => FakeMailbox([
    apiMessage(
      'n1',
      from: 'Netflix <info@netflix.com>',
      subject: 'Your receipt',
      body: 'Monthly membership\nDate 06 Sep 2026\nTotal PKR 1,100',
    ),
    apiMessage(
      'c1',
      from: 'ChatGPT <noreply@openai.com>',
      subject: 'Welcome to ChatGPT Plus',
      body:
          'Welcome to ChatGPT Plus\nYour free trial ends on 20 Sep 2026\n'
          'Then USD 20.00/month',
    ),
  ]);

  testWidgets('new account (new flow) → connect Gmail → review → confirmed '
      'imports become subscriptions with reminders; a rescan adds nothing', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final b = await testBackend(
      user: MockUser(
        uid: 'u1',
        email: 'u1@example.com',
        displayName: 'New User',
        isEmailVerified: true,
      ),
    );
    final box = mailbox();
    final auth = FakeAuthorizer();
    await pumpOneVault(
      tester,
      b,
      extra: [
        gmailAuthorizerProvider.overrideWithValue(auth),
        httpClientProvider.overrideWithValue(box.client()),
      ],
    );
    // New authentication flow: welcome → sign in → appearance → setup.
    expect(find.byKey(const Key('welcome-google')), findsOneWidget);
    await b.auth.signInWithEmailAndPassword(
      email: 'u1@example.com',
      password: 'password12',
    );
    await settle(tester);
    await _tapVisible(tester, const Key('appearance-continue'));
    await _tapVisible(tester, const Key('onboarding-finish'));
    expect(find.text('HOME'), findsOneWidget);
    // Google sign-in for OneVault never asked for Gmail.
    expect(auth.connectCalls, 0);

    await _openGmail(tester);
    await _tapVisible(tester, const Key('gmail-connect'));
    await tester.tap(find.text('Continue'));
    await settle(tester);
    expect(auth.connectCalls, 1);
    await _scan(tester);
    expect(find.byKey(const Key('gmail-candidate-Netflix')), findsOneWidget);
    expect(
      find.byKey(const Key('gmail-candidate-ChatGPT Plus')),
      findsOneWidget,
    );
    final subs = b.firestore.collection('users/u1/subscriptions');
    expect((await subs.get()).docs, isEmpty, reason: 'nothing auto-imported');

    await _importViaForm(tester, 'Netflix');
    await _importViaForm(tester, 'ChatGPT Plus');
    await _syncReminders(tester);

    final docs = {
      for (final d in (await subs.get()).docs) d.data()['serviceName']: d,
    };
    expect(docs.keys.toSet(), {'Netflix', 'ChatGPT Plus'});
    final netflix = docs['Netflix']!.data();
    expect(netflix['amountMinor'], 110000);
    expect(netflix['currency'], 'PKR');
    expect(netflix['interval'], 'monthly');
    expect(netflix['firstBillingDate'], '2026-09-06');
    expect(netflix['status'], 'active');
    expect(netflix['source'], 'gmail');
    expect(netflix['sourceRef'], gmailSourceRef('n1'));
    final chatgpt = docs['ChatGPT Plus']!.data();
    expect(chatgpt['status'], 'trial');
    expect(chatgpt['trialEndDate'], '2026-09-20');
    expect(chatgpt['currency'], 'USD');
    expect(chatgpt['amountMinor'], 2000);
    // History: each import recorded.
    for (final d in docs.values) {
      final events = await d.reference.collection('events').get();
      expect(events.docs, isNotEmpty);
    }

    // Reminders: Netflix renews 2026-10-06 → reminder 3 days before;
    // the ChatGPT trial ends 2026-09-20 → trial reminder 3 days before.
    final pending = b.notifications.pending.values.toList();
    expect(
      pending.any(
        (r) =>
            r.subscriptionId == docs['Netflix']!.id &&
            r.kind == ReminderKind.renewal &&
            r.date.toIso() == '2026-10-03',
      ),
      isTrue,
      reason: 'Netflix renewal reminder',
    );
    expect(
      pending.any(
        (r) =>
            r.subscriptionId == docs['ChatGPT Plus']!.id &&
            r.kind == ReminderKind.trialEnd &&
            r.date.toIso() == '2026-09-17',
      ),
      isTrue,
      reason: 'trial-ending reminder',
    );
    final reminderIds = b.notifications.pending.keys.toSet();
    final scheduleCalls = b.notifications.scheduleCalls;
    final updatedAt = {
      for (final d in (await subs.get()).docs) d.id: d.data()['updatedAt'],
    };

    // Rescan: nothing new is offered, nothing is changed or duplicated.
    await tester.pageBack();
    await settle(tester);
    await _scan(tester);
    expect(find.byKey(const Key('gmail-candidate-Netflix')), findsNothing);
    expect(find.byKey(const Key('gmail-candidate-ChatGPT Plus')), findsNothing);
    await _syncReminders(tester);
    final after = (await subs.get()).docs;
    expect(after, hasLength(2), reason: 'no duplicate records');
    for (final d in after) {
      expect(d.data()['updatedAt'], updatedAt[d.id], reason: 'not modified');
    }
    expect(b.notifications.pending.keys.toSet(), reminderIds);
    expect(
      b.notifications.scheduleCalls,
      scheduleCalls,
      reason: 'no duplicate notifications',
    );
    // Read-only: no Gmail write/modify/send requests.
    expect(
      box.requests.where(
        (r) => r.method != 'GET' && r.url.host == 'gmail.googleapis.com',
      ),
      isEmpty,
    );
  });

  testWidgets('existing account: a different price is only a suggestion; '
      'the record changes only after explicit confirmation', (tester) async {
    setViewport(tester, a16Size);
    final b = await readyBackend();
    final col = b.firestore.collection('users/u1/subscriptions');
    await col.doc('net').set({
      'serviceName': 'Netflix',
      'serviceId': 'netflix',
      'plan': '',
      'amountMinor': 95000,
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
    final box = mailbox();
    final auth = FakeAuthorizer();
    await pumpOneVault(
      tester,
      b,
      extra: [
        gmailAuthorizerProvider.overrideWithValue(auth),
        httpClientProvider.overrideWithValue(box.client()),
      ],
    );
    await _openGmail(tester);
    await _tapVisible(tester, const Key('gmail-connect'));
    await tester.tap(find.text('Continue'));
    await settle(tester);
    await _scan(tester);
    // Shown as a price difference, not a new subscription.
    expect(find.byKey(const Key('gmail-candidate-Netflix')), findsOneWidget);
    expect(find.textContaining('price'), findsWidgets);
    expect(
      (await col.doc('net').get()).data()!['amountMinor'],
      95000,
      reason: 'scan never modifies records',
    );
    expect((await col.get()).docs, hasLength(1));
  });
}
