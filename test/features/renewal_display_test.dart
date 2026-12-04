import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/core/widgets/ov_surfaces.dart';

import '../helpers/test_app.dart';

/// testNow is 2026-09-10.
Map<String, Object?> doc({
  required String name,
  required String start,
  String status = 'active',
  String? first,
  String? trialEnd,
  String? cancelledOn,
  String? pausedOn,
}) => {
  'serviceName': name,
  'plan': '',
  'amountMinor': 10000,
  'currency': 'PKR',
  'interval': 'monthly',
  'startDate': start,
  'firstBillingDate': first ?? start,
  'trialEndDate': trialEnd,
  'category': 'other',
  'status': status,
  'archived': false,
  'source': 'manual',
  'cancelledOn': cancelledOn,
  'pausedOn': pausedOn,
  'pendingDeletion': false,
};

Future<void> openDetail(WidgetTester tester, Map<String, Object?> data) async {
  setViewport(tester, a16Size);
  final b = await readyBackend();
  await b.firestore.collection('users/u1/subscriptions').add(data);
  await pumpOneVault(tester, b);
  final name = data['serviceName']! as String;
  await tester.scrollUntilVisible(
    find.text(name),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(find.text(name));
  await settle(tester, frames: 5);
  await tester.tap(find.text(name));
  await settle(tester);
}

String factValue(WidgetTester tester, Key key) => tester
    .widget<OvUrgentText>(
      find.descendant(of: find.byKey(key), matching: find.byType(OvUrgentText)),
    )
    .text;

bool factUrgent(WidgetTester tester, Key key) => tester
    .widget<OvUrgentText>(
      find.descendant(of: find.byKey(key), matching: find.byType(OvUrgentText)),
    )
    .urgent;

void main() {
  const daysLeft = Key('detail-days-left');
  const stopped = Key('detail-renewal-stopped');

  testWidgets('renewal today shows Today with urgent styling', (tester) async {
    await openDetail(tester, doc(name: 'Alpha', start: '2026-01-10'));
    expect(find.text('Next renewal'), findsOneWidget);
    expect(factValue(tester, daysLeft), 'Today');
    expect(factUrgent(tester, daysLeft), isTrue);
  });

  testWidgets('renewal tomorrow shows 1', (tester) async {
    await openDetail(tester, doc(name: 'Bravo', start: '2026-01-11'));
    expect(factValue(tester, daysLeft), '1');
    expect(factUrgent(tester, daysLeft), isTrue);
  });

  testWidgets('a distant renewal is not urgent', (tester) async {
    await openDetail(tester, doc(name: 'Charlie', start: '2026-01-25'));
    expect(factValue(tester, daysLeft), '15');
    expect(factUrgent(tester, daysLeft), isFalse);
  });

  testWidgets('paused shows no countdown', (tester) async {
    await openDetail(
      tester,
      doc(
        name: 'Delta',
        start: '2026-01-10',
        status: 'paused',
        pausedOn: '2026-08-01',
      ),
    );
    expect(find.byKey(daysLeft), findsNothing);
    expect(find.text('Next renewal'), findsNothing);
    expect(
      factValue(tester, stopped),
      'Paused · No charges expected while paused',
    );
    expect(factUrgent(tester, stopped), isFalse);
  });

  testWidgets('cancelled shows no countdown', (tester) async {
    await openDetail(
      tester,
      doc(
        name: 'Echo',
        start: '2026-01-10',
        status: 'cancelled',
        cancelledOn: '2026-07-01',
      ),
    );
    expect(find.byKey(daysLeft), findsNothing);
    expect(
      factValue(tester, stopped),
      'Cancelled · No further charges expected',
    );
  });

  testWidgets('running trial shows the first charge date', (tester) async {
    await openDetail(
      tester,
      doc(
        name: 'Foxtrot',
        start: '2026-09-01',
        first: '2026-09-15',
        status: 'trial',
        trialEnd: '2026-09-15',
      ),
    );
    expect(find.text('First charge'), findsOneWidget);
    expect(find.text('15 Sep 2026'), findsWidgets);
    expect(factValue(tester, daysLeft), '5');
  });

  testWidgets('ended unconfirmed trial asks instead of counting down', (
    tester,
  ) async {
    await openDetail(
      tester,
      doc(
        name: 'Golf',
        start: '2026-08-01',
        first: '2026-09-01',
        status: 'trial',
        trialEnd: '2026-09-01',
      ),
    );
    expect(find.byKey(daysLeft), findsNothing);
    expect(find.text('01 Sep 2026 · unconfirmed'), findsOneWidget);
    expect(find.byKey(const Key('trial-converted')), findsOneWidget);
  });

  testWidgets('list rows use the same labels and urgency', (tester) async {
    setViewport(tester, a16Size);
    final b = await readyBackend();
    final col = b.firestore.collection('users/u1/subscriptions');
    await col.add(doc(name: 'Today Co', start: '2026-01-10'));
    await col.add(doc(name: 'Later Co', start: '2026-01-25'));
    await col.add(
      doc(
        name: 'Paused Co',
        start: '2026-01-10',
        status: 'paused',
        pausedOn: '2026-08-01',
      ),
    );
    await pumpOneVault(tester, b);
    final rows = tester
        .widgetList<OvUrgentText>(find.byKey(const Key('tile-renewal')))
        .map((w) => (w.text, w.urgent))
        .toList();
    expect(rows, contains(('Renews today', true)));
    expect(rows, contains(('15 days left', false)));
    expect(rows, contains(('Paused', false)));
    expect(rows.any((r) => r.$1.contains('-')), isFalse);
  });
}
