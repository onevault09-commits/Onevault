import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

Future<void> addSubscription(
  WidgetTester tester, {
  required String name,
  required String amount,
}) async {
  await tester.enterText(find.byKey(const Key('form-name')), name);
  await tester.enterText(find.byKey(const Key('form-amount')), amount);
  await tester.tap(find.byKey(const Key('form-save')));
  await settle(tester);
}

void main() {
  testWidgets('add a subscription from the empty home and see it everywhere', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final b = await readyBackend();
    await pumpOneVault(tester, b);
    expect(find.text('Nothing tracked yet'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('home-add-first')));
    await tester.tap(find.byKey(const Key('home-add-first')));
    await settle(tester);
    await addSubscription(tester, name: 'Netflix', amount: '1,100');

    // Detail screen with the creation event.
    expect(find.text('SUBSCRIPTION'), findsOneWidget);
    expect(find.text('Rs 1,100'), findsWidgets);
    await tester.scrollUntilVisible(
      find.textContaining('Added at Rs 1,100'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.textContaining('Added at Rs 1,100'), findsOneWidget);

    final docs = await b.firestore.collection('users/u1/subscriptions').get();
    expect(docs.docs.single.data()['amountMinor'], 110000);
    expect(docs.docs.single.data()['currency'], 'PKR');

    // Reminders were scheduled for the new subscription.
    await tester.pump(const Duration(seconds: 1));
    expect(b.notifications.pending, isNotEmpty);

    await tester.pageBack();
    await settle(tester);
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('Rs 1,100'), findsWidgets);
  });

  testWidgets('duplicate warning before saving the same service twice', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final b = await readyBackend();
    await pumpOneVault(tester, b);
    await tester.ensureVisible(find.byKey(const Key('home-add-first')));
    await tester.tap(find.byKey(const Key('home-add-first')));
    await settle(tester);
    await addSubscription(tester, name: 'Spotify', amount: '349');
    await tester.pageBack();
    await settle(tester);

    await tester.tap(find.byKey(const Key('nav-add')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('add-manual')));
    await settle(tester);
    await addSubscription(tester, name: 'spotify', amount: '349');
    expect(find.text('Possible duplicate'), findsOneWidget);
    await tester.tap(find.text('Go back'));
    await settle(tester);
    expect(
      (await b.firestore.collection('users/u1/subscriptions').get()).docs,
      hasLength(1),
    );

    await tester.tap(find.byKey(const Key('form-save')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('duplicate-save-anyway')));
    await settle(tester);
    expect(
      (await b.firestore.collection('users/u1/subscriptions').get()).docs,
      hasLength(2),
    );
  });

  testWidgets(
    'pause, resume, mark cancelled, archive and delete with history',
    (tester) async {
      setViewport(tester, a16Size);
      final b = await readyBackend();
      await pumpOneVault(tester, b);
      await tester.ensureVisible(find.byKey(const Key('home-add-first')));
      await tester.tap(find.byKey(const Key('home-add-first')));
      await settle(tester);
      await addSubscription(tester, name: 'Notion', amount: '500');

      Future<void> tapAction(String key) async {
        await tester.scrollUntilVisible(
          find.byKey(Key(key)),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.byKey(Key(key)));
        await settle(tester, frames: 5);
        await tester.tap(find.byKey(Key(key)));
        await settle(tester);
      }

      await tapAction('detail-pause');
      expect(find.text('Paused'), findsWidgets);
      await tapAction('detail-resume');
      await tapAction('detail-mark-cancelled');
      // The confirmation explains OneVault does not cancel with the provider.
      expect(find.textContaining('does not cancel anything'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Mark as cancelled'),
        ),
      );
      await settle(tester);
      final id = (await b.firestore.collection('users/u1/subscriptions').get())
          .docs
          .single
          .id;
      final stored = (await b.firestore.doc('users/u1/subscriptions/$id').get())
          .data()!;
      expect(stored['status'], 'cancelled');
      expect(stored['cancelledOn'], '2026-09-10');
      final events = await b.firestore
          .collection('users/u1/subscriptions/$id/events')
          .get();
      expect(events.docs.map((d) => d.data()['type'] as String).toSet(), {
        'created',
        'paused',
        'resumed',
        'cancelled',
      });

      await tapAction('detail-archive');
      expect(
        (await b.firestore.doc('users/u1/subscriptions/$id').get())
            .data()!['archived'],
        isTrue,
      );

      await tapAction('detail-delete');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await settle(tester);
      expect(
        (await b.firestore.doc('users/u1/subscriptions/$id').get()).exists,
        isFalse,
      );
      expect(
        (await b.firestore
                .collection('users/u1/subscriptions/$id/events')
                .get())
            .docs,
        isEmpty,
      );
    },
  );

  testWidgets('search and status filter on the full list', (tester) async {
    setViewport(tester, a16Size);
    final b = await readyBackend();
    for (final (n, a) in [
      ('Netflix', 110000),
      ('Spotify', 34900),
      ('Google One', 65000),
    ]) {
      await b.firestore.collection('users/u1/subscriptions').add({
        'serviceName': n,
        'plan': '',
        'amountMinor': a,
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
    }
    await pumpOneVault(tester, b);
    expect(find.text('3'), findsWidgets); // active count
    await tester.tap(find.byTooltip('Search subscriptions'));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('ledger-search')), 'goo');
    await settle(tester, frames: 5);
    expect(find.text('Google One'), findsOneWidget);
    expect(find.text('Netflix'), findsNothing);
    await tester.enterText(find.byKey(const Key('ledger-search')), 'zzz');
    await settle(tester, frames: 5);
    expect(find.text('No matches'), findsOneWidget);
  });

  for (final size in [a16Size, smallSize]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('ledger screens fit at $size x$scale', (tester) async {
        setViewport(tester, size, textScale: scale);
        final b = await readyBackend();
        await b.firestore.collection('users/u1/subscriptions').add({
          'serviceName': 'Adobe Creative Cloud',
          'plan': 'Photography Plan',
          'amountMinor': 270000,
          'currency': 'PKR',
          'interval': 'monthly',
          'startDate': '2026-01-12',
          'firstBillingDate': '2026-01-12',
          'category': 'software',
          'status': 'active',
          'archived': false,
          'source': 'manual',
          'pendingDeletion': false,
        });
        await b.firestore.collection('users/u1/subscriptions').add({
          'serviceName': 'Spotify',
          'plan': '',
          'amountMinor': 999,
          'currency': 'USD',
          'interval': 'yearly',
          'startDate': '2026-01-12',
          'firstBillingDate': '2026-01-12',
          'category': 'music',
          'status': 'trial',
          'trialEndDate': '2026-09-12',
          'archived': false,
          'source': 'manual',
          'pendingDeletion': false,
        });
        await pumpOneVault(tester, b);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Adobe Creative Cloud'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Adobe Creative Cloud'));
        await settle(tester, frames: 5);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Adobe Creative Cloud'));
        await settle(tester);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('detail-edit')));
        await settle(tester);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
