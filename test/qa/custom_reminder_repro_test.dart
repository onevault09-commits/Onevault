import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

/// Opens a Settings row by title, scrolling the (lazy) vertical list.
Future<void> _openSettingsRow(WidgetTester tester, String title) async {
  await tester.tap(find.text('SETTINGS'));
  await settle(tester);
  await tester.scrollUntilVisible(
    find.text(title),
    150,
    scrollable: find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first,
  );
  await settle(tester);
  await tester.tap(find.text(title));
  await settle(tester);
}

/// Waits out a dialog/sheet exit animation frame by frame so errors thrown
/// during the animation are caught.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Map<String, Object?> testSubscriptionDoc(String id) => {
  'serviceName': 'Netflix',
  'serviceId': 'netflix',
  'plan': 'Standard',
  'amountMinor': 150000,
  'currency': 'PKR',
  'interval': 'monthly',
  'startDate': '2026-01-15',
  'firstBillingDate': '2026-01-15',
  'category': 'streaming',
  'status': 'active',
  'archived': false,
  'source': 'manual',
  'pendingDeletion': false,
};

/// Reproduces the reported custom-reminder error through the real UI.
void main() {
  testWidgets('custom reminder lead time from Settings saves without errors', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final b = await readyBackend();
    await pumpOneVault(tester, b);
    await _openSettingsRow(tester, 'Reminder settings');
    await tester.tap(find.text('Custom'));
    await settle(tester);
    expect(find.text('Custom reminder'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('custom-lead-input')), '14');
    await tester.tap(find.byKey(const Key('custom-lead-save')));
    // Previously: "TextEditingController was used after being disposed"
    // while the dialog animated out.
    await _frames(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('lead-save')));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(
      (await b.firestore.doc('users/u1').get()).data()!['reminderLeadDays'],
      14,
    );
    expect(find.textContaining('14 days before'), findsWidgets);
  });

  for (final scale in [1.0, 1.3, 1.5, 2.0]) {
    testWidgets('Notifications › Remind me › Custom at 360x690, text $scale', (
      tester,
    ) async {
      setViewport(tester, smallSize, textScale: scale);
      final b = await readyBackend();
      await pumpOneVault(tester, b);
      await _openSettingsRow(tester, 'Notifications');
      await tester.tap(find.byKey(const Key('notifications-lead')));
      await settle(tester);
      expect(tester.takeException(), isNull, reason: 'sheet layout');
      final custom = find.text('Custom');
      await tester.ensureVisible(custom);
      await tester.tap(custom);
      await settle(tester);
      // Invalid value is rejected in place; nothing is saved.
      await tester.enterText(find.byKey(const Key('custom-lead-input')), '45');
      await tester.tap(find.byKey(const Key('custom-lead-save')));
      await settle(tester);
      expect(find.textContaining('from 0 to 30'), findsOneWidget);
      expect(find.text('Custom reminder'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('custom-lead-input')), '10');
      await tester.tap(find.byKey(const Key('custom-lead-save')));
      await _frames(tester);
      expect(tester.takeException(), isNull);
      final save = find.byKey(const Key('lead-save'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(
        (await b.firestore.doc('users/u1').get()).data()!['reminderLeadDays'],
        10,
      );
    });
  }

  testWidgets('scheduling failures are shown on the Notifications screen', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final b = await readyBackend();
    b.notifications.failSchedule = true;
    await b.firestore
        .doc('users/u1/subscriptions/s1')
        .set(testSubscriptionDoc('s1'));
    await pumpOneVault(tester, b);
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    await _openSettingsRow(tester, 'Notifications');
    expect(find.byKey(const Key('reminder-health')), findsOneWidget);
    expect(find.textContaining('could not be scheduled'), findsOneWidget);
  });
}
