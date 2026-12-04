import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/features/authentication/application/auth_actions.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';
import 'package:onevault/features/settings/application/theme_controller.dart';
import 'package:onevault/features/settings/domain/user_profile.dart';
import 'package:onevault/features/subscriptions/application/ledger_providers.dart';

import 'package:onevault/features/gmail/application/gmail_controller.dart';

import '../application/gmail_test.dart' show FakeAuthorizer, FakeMailbox;
import '../helpers/test_app.dart';

/// Two people using OneVault on the same phone, one after the other.
void main() {
  Future<void> seedProfile(
    TestBackend b,
    String uid, {
    required String currency,
    required int lead,
    required String theme,
  }) => b.firestore.doc('users/$uid').set({
    'uid': uid,
    'displayName': uid,
    'email': '$uid@example.com',
    'currencyPreference': currency,
    'reminderLeadDays': lead,
    'themePreference': theme,
    'aiEnabled': false,
    'notificationsEnabled': true,
    'onboardingCompleted': true,
    'defaultView': 'list',
  });

  Future<void> addSub(TestBackend b, String uid, String name) =>
      b.firestore.collection('users/$uid/subscriptions').add({
        'serviceName': name,
        'plan': '',
        'amountMinor': 10000,
        'currency': 'PKR',
        'interval': 'monthly',
        'startDate': '2026-01-15',
        'firstBillingDate': '2026-01-15',
        'category': 'other',
        'status': 'active',
        'archived': false,
        'source': 'manual',
        'pendingDeletion': false,
      });

  Future<void> signOut(WidgetTester tester, ProviderContainer c) async {
    await c.read(authActionsProvider).signOut();
    await settle(tester);
    expect(find.text('Continue with Google'), findsOneWidget);
  }

  Future<void> signInAs(
    WidgetTester tester,
    TestBackend b,
    MockUser user,
  ) async {
    b.auth.mockUser = user;
    await tester.tap(find.text('Sign in with email'));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('login-email')), user.email!);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('login-password')),
        matching: find.byType(EditableText),
      ),
      'goodpass1',
    );
    await tester.tap(find.byKey(const Key('login-submit')));
    await settle(tester, frames: 40);
  }

  testWidgets(
    'preferences, theme and ledger belong to the signed-in user only',
    (tester) async {
      setViewport(tester, a16Size);
      final b = await testBackend(
        user: MockUser(
          uid: 'alice',
          email: 'alice@example.com',
          isEmailVerified: true,
        ),
        signedIn: true,
      );
      await seedProfile(b, 'alice', currency: 'USD', lead: 7, theme: 'light');
      await seedProfile(b, 'bob', currency: 'PKR', lead: 1, theme: 'dark');
      await addSub(b, 'alice', 'Alice Music');
      await addSub(b, 'bob', 'Bob Cloud');
      await b.local.setBool('notifPrompted', true);
      await b.local.setString('gmailEmail', 'alice@gmail.com');
      final gmailAuth = FakeAuthorizer();
      await pumpOneVault(
        tester,
        b,
        extra: [
          gmailAuthorizerProvider.overrideWithValue(gmailAuth),
          httpClientProvider.overrideWithValue(FakeMailbox([]).client()),
        ],
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );

      // Alice's session.
      expect(c.read(gmailControllerProvider).email, 'alice@gmail.com');
      await settle(tester, frames: 10); // let reminders sync
      expect(
        b.notifications.pending.values.map((r) => r.title),
        everyElement(contains('Alice Music')),
      );
      expect(b.notifications.pending, isNotEmpty);
      expect(find.text('Alice Music'), findsOneWidget);
      expect(c.read(preferredCurrencyProvider), 'USD');
      expect(c.read(profileProvider).value!.reminderLeadDays, 7);
      expect(c.read(themeControllerProvider), ThemePreference.light);
      c.read(ledgerFilterProvider.notifier).setQuery('alice');

      await signOut(tester, c);
      await signInAs(
        tester,
        b,
        MockUser(uid: 'bob', email: 'bob@example.com', isEmailVerified: true),
      );

      // Bob sees only his own data and settings.
      expect(find.text('HOME'), findsOneWidget);
      expect(find.text('Bob Cloud'), findsOneWidget);
      expect(find.text('Alice Music'), findsNothing);
      expect(c.read(preferredCurrencyProvider), 'PKR');
      expect(c.read(profileProvider).value!.reminderLeadDays, 1);
      expect(c.read(profileProvider).value!.uid, 'bob');
      expect(c.read(themeControllerProvider), ThemePreference.dark);
      expect(c.read(ledgerFilterProvider).query, isEmpty);

      // Gmail: Bob starts disconnected, as shown in Settings.
      expect(
        c.read(gmailControllerProvider).connection,
        GmailConnection.disconnected,
      );
      expect(b.local.getString('gmailEmail'), isNull);
      await tester.tap(find.text('SETTINGS'));
      await settle(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings-gmail')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Off · optional, read-only'), findsOneWidget);
      expect(find.text('alice@gmail.com'), findsNothing);

      // Reminders on the phone are now Bob's only.
      await settle(tester, frames: 10);
      final titles = b.notifications.pending.values
          .map((r) => r.title)
          .toList();
      expect(titles, isNotEmpty);
      expect(titles, everyElement(contains('Bob Cloud')));

      // The full list (which applies the search filter) shows Bob's record
      // with an empty search box: Alice's "alice" query did not carry over.
      await tester.tap(find.text('HOME'));
      await settle(tester);
      await tester.tap(find.text('See all'));
      await settle(tester);
      expect(find.text('SUBSCRIPTIONS'), findsOneWidget);
      expect(find.text('Bob Cloud'), findsOneWidget);
      final search = tester.widget<TextField>(
        find.byKey(const Key('ledger-search')),
      );
      expect(search.controller!.text, isEmpty);

      // Alice's preferences were not overwritten by Bob's session.
      final alice = (await b.firestore.doc('users/alice').get()).data()!;
      expect(alice['currencyPreference'], 'USD');
      expect(alice['reminderLeadDays'], 7);
      expect(alice['themePreference'], 'light');
    },
  );

  testWidgets(
    'a resend-email cooldown does not carry over to another account',
    (tester) async {
      setViewport(tester, a16Size);
      final b = await testBackend(
        user: MockUser(
          uid: 'u3',
          email: 'u3@example.com',
          isEmailVerified: false,
        ),
        signedIn: true,
      );
      await pumpOneVault(tester, b);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(find.text('VERIFY EMAIL'), findsOneWidget);

      await c.read(resendCooldownProvider.notifier).start();
      await tester.pump();
      expect(c.read(resendCooldownProvider), 60);
      expect(find.textContaining('Resend email in'), findsOneWidget);

      await tester.tap(find.text('Use a different account'));
      await settle(tester);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(b.local.getInt('resendAt'), isNull);

      await signInAs(
        tester,
        b,
        MockUser(uid: 'u4', email: 'u4@example.com', isEmailVerified: false),
      );
      expect(find.text('VERIFY EMAIL'), findsOneWidget);
      expect(c.read(resendCooldownProvider), 0);
      expect(find.text('Resend verification email'), findsOneWidget);
      // Unmount to stop the verification polling timer.
      await tester.pumpWidget(const SizedBox());
    },
  );
}
