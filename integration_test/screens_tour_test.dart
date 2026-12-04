// Visual review helper: seeds sample data and pauses on each main screen so
// screenshots can be captured with `adb exec-out screencap -p`. Prints
// "TOUR:<name>" when a screen is ready. Uses the Firebase emulators only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/app.dart';
import 'package:onevault/bootstrap.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/settings/data/profile_repository.dart';
import 'package:onevault/features/subscriptions/data/subscription_repository.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';

import 'emulator_support.dart';

const pause = Duration(seconds: 6);

Future<void> hold(WidgetTester tester, String name) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  debugPrint('TOUR:$name');
  final end = DateTime.now().add(pause);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Scrolls the vertical list until [finder] is built and visible (lists are
/// lazy, so at large text sizes rows may not exist until scrolled to).
Future<void> reveal(WidgetTester tester, Finder finder) async {
  final vertical = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  for (var i = 0; i < 6; i++) {
    await tester.drag(
      vertical.first,
      const Offset(0, 800),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  for (var i = 0; i < 30 && finder.evaluate().isEmpty; i++) {
    await tester.drag(
      vertical.first,
      const Offset(0, -200),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 300));
}

Subscription s(
  String name,
  String plan,
  int amount,
  SubscriptionCategory cat,
  LocalDate start, {
  SubscriptionStatus status = SubscriptionStatus.active,
  LocalDate? trialEnd,
}) => Subscription(
  id: '',
  serviceName: name,
  plan: plan,
  amountMinor: amount,
  currency: 'PKR',
  interval: BillingInterval.monthly,
  startDate: start,
  firstBillingDate: trialEnd ?? start,
  trialEndDate: trialEnd,
  category: cat,
  status: status,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('screen tour', (tester) async {
    final overrides = await bootstrap();
    await FirebaseAuth.instance.signOut();
    await AuthEmulator.clearAccounts();
    await FirestoreEmulator.clear();

    await tester.pumpWidget(
      ProviderScope(overrides: overrides, child: const OneVaultApp()),
    );
    await hold(tester, 'welcome');

    const email = 'qasim.zahid@example.com';
    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: 'goodpass1',
    );
    await cred.user!.updateDisplayName('Qasim Zahid');
    await cred.user!.sendEmailVerification();
    await AuthEmulator.verifyEmail(email);
    await cred.user!.reload();
    await FirebaseAuth.instance.currentUser!.getIdToken(true);
    final user = FirebaseAuth.instance.currentUser!;
    await ProfileRepository(FirebaseFirestore.instance).ensureProfile(user);
    await ProfileRepository(FirebaseFirestore.instance)
        .updatePreferences(user.uid, {'onboardingCompleted': true});
    final repo = SubscriptionRepository(FirebaseFirestore.instance);
    final today = LocalDate.today();
    LocalDate daysAgo(int n) => today.addDays(-n);
    for (final sub in [
      s(
        'Netflix',
        'Standard Plan',
        110000,
        SubscriptionCategory.streaming,
        daysAgo(140).addDays(3 - 0),
      ),
      s(
        'Spotify',
        'Premium Individual',
        34900,
        SubscriptionCategory.music,
        daysAgo(170),
      ),
      s(
        'Google One',
        '200 GB',
        65000,
        SubscriptionCategory.cloud,
        daysAgo(100),
      ),
      s(
        'Notion',
        'Personal Pro',
        50000,
        SubscriptionCategory.productivity,
        daysAgo(60),
      ),
      s(
        'YouTube Premium',
        'Premium',
        25000,
        SubscriptionCategory.streaming,
        daysAgo(40),
      ),
      s(
        'ChatGPT Plus',
        'Monthly Plan',
        140000,
        SubscriptionCategory.productivity,
        daysAgo(10),
        status: SubscriptionStatus.trial,
        trialEnd: today.addDays(2),
      ),
    ]) {
      await repo.create(user.uid, sub);
    }
    // Force a user change so the app picks up verification state.
    await FirebaseAuth.instance.currentUser!.reload();
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.text('HOME').evaluate().isNotEmpty) break;
    }
    await hold(tester, 'home');

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await hold(tester, 'home_scrolled');

    await reveal(tester, find.text('Netflix'));
    await tester.tap(find.text('Netflix').first);
    await hold(tester, 'detail');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -700));
    await hold(tester, 'detail_scrolled');
    await tester.tap(find.byKey(const Key('detail-edit')));
    await hold(tester, 'form');
    await tester.pageBack();
    await hold(tester, 'detail_back');
    await tester.pageBack();
    await hold(tester, 'home_again');

    await tester.tap(find.byKey(const Key('nav-add')));
    await hold(tester, 'add_sheet');
    await tester.tapAt(const Offset(200, 100));
    await hold(tester, 'closed_sheet');

    await tester.tap(find.text('SETTINGS'));
    await hold(tester, 'settings');
    await tester.tap(find.text('RECEIPTS'));
    await hold(tester, 'receipts');
    await tester.tap(find.text('INSIGHTS'));
    await hold(tester, 'insights');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -650));
    await hold(tester, 'insights_2');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -650));
    await hold(tester, 'insights_3');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 3000));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const Key('insights-report')));
    await hold(tester, 'report');
    await tester.pageBack();
    await hold(tester, 'insights_back');

    await tester.tap(find.text('HOME'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await hold(tester, 'home_tab');
    await tester.tap(find.byKey(const Key('home-assistant')));
    await hold(tester, 'assistant_off');
    await tester.pageBack();
    await hold(tester, 'home_back2');

    await reveal(tester, find.text('Netflix'));
    await tester.tap(find.text('Netflix').first);
    await hold(tester, 'detail_again');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -900));
    await hold(tester, 'detail_cancel');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -500));
    await hold(tester, 'detail_cancel_2');
    final write = find.byKey(const Key('cancel-write-email'));
    if (write.evaluate().isNotEmpty) {
      await tester.tap(write);
      await hold(tester, 'cancel_draft');
      await tester.pageBack();
      await hold(tester, 'detail_after_draft');
    }
    await tester.pageBack();
    await hold(tester, 'home_back3');

    await tester.tap(find.text('SETTINGS'));
    await hold(tester, 'settings_2');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -900));
    await hold(tester, 'settings_bottom');
    final ai = find.byKey(const Key('settings-ai'));
    await reveal(tester, ai);
    {
      await tester.tap(ai);
      await hold(tester, 'ai_settings');
      await tester.pageBack();
      await hold(tester, 'settings_back');
    }
    final del = find.byKey(const Key('settings-delete-account'));
    await reveal(tester, del);
    {
      await tester.tap(del);
      await hold(tester, 'delete_account');
      await tester.pageBack();
      await hold(tester, 'settings_back2');
    }
    // Light theme pass.
    await FirebaseFirestore.instance
        .doc('users/${FirebaseAuth.instance.currentUser!.uid}')
        .update({
          'themePreference': 'light',
          'updatedAt': FieldValue.serverTimestamp(),
        });
    await tester.tap(find.text('HOME'));
    await hold(tester, 'home_light');
    await tester.tap(find.text('INSIGHTS'));
    await hold(tester, 'insights_light');
    await tester.tap(find.text('RECEIPTS'));
    await hold(tester, 'receipts_light');
  }, timeout: const Timeout(Duration(minutes: 10)));
}
