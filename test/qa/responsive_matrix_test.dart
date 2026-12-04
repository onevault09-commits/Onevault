import 'dart:async';

import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/core/routing/app_router.dart';
import 'package:onevault/core/widgets/ov_surfaces.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/analytics/presentation/report_routes.dart';
import 'package:onevault/features/assistant/application/assistant_controller.dart';
import 'package:onevault/features/assistant/presentation/assistant_routes.dart';
import 'package:onevault/features/gmail/application/gmail_controller.dart';
import 'package:onevault/features/gmail/presentation/gmail_routes.dart';
import 'package:onevault/features/receipts/application/receipt_import.dart';
import 'package:onevault/features/receipts/data/receipt_files.dart';
import 'package:onevault/features/receipts/domain/receipt.dart';
import 'package:onevault/features/receipts/domain/receipt_extraction.dart';
import 'package:onevault/features/receipts/domain/receipt_parser.dart';
import 'package:onevault/features/receipts/presentation/receipt_routes.dart';
import 'package:onevault/features/settings/presentation/settings_extra_rows.dart';
import 'package:onevault/features/subscriptions/presentation/sub_routes.dart';

import '../application/gmail_test.dart' show FakeAuthorizer, FakeMailbox;
import '../domain/phase4_domain_test.dart' show FakeAiClient;
import '../helpers/real_fonts.dart';
import '../helpers/test_app.dart';

/// Application-wide responsive sweep: every screen and bottom sheet at
/// 360x690 and Galaxy A16 size, text scale 1.0/1.3/1.5/2.0, dark and light,
/// seeded with very long names and very large amounts. Layout overflow
/// throws in tests, so every combination must render, scroll and leave
/// without an exception. Truncated text is collected and must be empty
/// unless the truncation is deliberate (see [_allowedTruncation]).
const _longName = 'Adobe Creative Cloud All Apps Photography Professional';

/// Texts that are deliberately limited to a fixed number of lines (with the
/// full value reachable elsewhere, e.g. on the detail screen).
bool _allowedTruncation(String text) => false;

final _truncated = <String>{};

void _collectTruncation(WidgetTester tester, String where) {
  // Only on-stage text (skips kept-alive tabs and covered routes).
  final onstage = find.byType(RichText).evaluate();
  for (final e in onstage) {
    final p = e.renderObject;
    // Cut off by a line limit, or a single-line text running past its box.
    final singleLine = p is RenderParagraph && (p.maxLines == 1 || !p.softWrap);
    final runsPast =
        singleLine &&
        p.attached &&
        p.getMaxIntrinsicWidth(double.infinity) > p.size.width + 0.5;
    if (p is RenderParagraph &&
        p.attached &&
        (p.didExceedMaxLines || runsPast)) {
      final text = p.text.toPlainText();
      if (!_allowedTruncation(text)) _truncated.add('$where :: $text');
    }
  }
}

Future<void> _scrollAll(WidgetTester tester, String where) async {
  final vertical = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  if (vertical.evaluate().isEmpty) return;
  for (var i = 0; i < 5; i++) {
    await tester.drag(
      vertical.last,
      const Offset(0, -400),
      warnIfMissed: false,
    );
    await settle(tester, frames: 3);
    expect(tester.takeException(), isNull, reason: 'scrolling $where');
    _collectTruncation(tester, where);
  }
}

Future<void> _seed(TestBackend b, String theme) async {
  await b.firestore.doc('users/u1').update({
    'themePreference': theme,
    'aiEnabled': true,
  });
  await b.local.setString(
    'gmailEmail',
    'very.long.address.for.testing@gmail.com',
  );
  final col = b.firestore.collection('users/u1/subscriptions');
  Map<String, Object?> sub(
    String name,
    int minor,
    String currency, {
    String status = 'active',
    String interval = 'monthly',
    String start = '2026-01-12',
    String? trialEnd,
  }) => {
    'serviceName': name,
    'plan': 'Professional Annual Plan With Extras',
    'amountMinor': minor,
    'currency': currency,
    'interval': interval,
    'startDate': start,
    'firstBillingDate': start,
    'trialEndDate': ?trialEnd,
    'category': 'software',
    'status': status,
    'archived': false,
    'source': 'manual',
    'pendingDeletion': false,
  };
  await col
      .doc('long')
      .set(sub(_longName, 99999999900, 'PKR', interval: 'yearly'));
  await col.doc('usd').set(sub('Spotify', 1199, 'USD'));
  await col
      .doc('trial')
      .set(
        sub(
          'YouTube Premium Family',
          0,
          'PKR',
          status: 'trial',
          trialEnd: '2026-09-11',
        ),
      );
  await col.doc('paused').set(sub('Netflix', 150000, 'PKR', status: 'paused'));
  await col
      .doc('cancelled')
      .set(sub('Coursera Plus', 499900, 'PKR', status: 'cancelled'));
  await b.firestore
      .doc('users/u1/receipts/r1')
      .set(
        Receipt(
          id: 'r1',
          merchant: _longName,
          plan: 'Photography Plan',
          amountMinor: 99999999900,
          currency: 'PKR',
          date: LocalDate(2026, 7, 26),
          kind: ReceiptKind.subscription,
          source: ReceiptSource.camera,
        ).toFirestore(),
      );
}

void main() {
  final receiptImport = ReceiptImport(
    localFile: 'missing.jpg',
    type: ReceiptFileType.jpeg,
    source: ReceiptSource.camera,
    extraction: ReceiptParser.parse(
      '$_longName\nProfessional Annual Plan\nSubtotal Rs 999,999,999.00\n'
      'Total Rs 999,999,999.00\nDate 26/07/2026\nRenews 26 Jul 2027',
    ),
    usedOcr: true,
    rawText: '...',
  );

  setUpAll(loadRealFonts);

  tearDownAll(() {
    // Printed for the QA report; the assertion below keeps it honest.
    for (final t in _truncated) {
      debugPrint('TRUNCATED $t');
    }
  });

  for (final size in [smallSize, a16Size]) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      for (final theme in ['dark', 'light']) {
        final combo =
            '${size.width.toInt()}x${size.height.toInt()} '
            'x$scale $theme';

        testWidgets('signed-out screens fit at $combo', (tester) async {
          setViewport(tester, size, textScale: scale);
          final b = await testBackend();
          await pumpOneVault(tester, b);
          final router = ProviderScope.containerOf(
            tester.element(find.byType(MaterialApp)),
          ).read(routerProvider);
          for (final route in [
            '/welcome',
            '/login',
            '/register',
            '/reset-password',
            '/privacy',
          ]) {
            router.go(route);
            await settle(tester, frames: 10);
            expect(tester.takeException(), isNull, reason: '$route $combo');
            expect(
              router.routerDelegate.currentConfiguration.last.matchedLocation,
              route,
            );
            _collectTruncation(tester, '$route $combo');
            await _scrollAll(tester, '$route $combo');
          }
        });

        testWidgets('verification screen fits at $combo', (tester) async {
          setViewport(tester, size, textScale: scale);
          final b = await testBackend(
            user: MockUser(
              uid: 'u9',
              email: 'a.really.long.email.address.for.layout@example.com',
              isEmailVerified: false,
            ),
            signedIn: true,
          );
          await pumpOneVault(tester, b);
          expect(find.textContaining('a.really.long.email'), findsWidgets);
          expect(tester.takeException(), isNull);
          _collectTruncation(tester, '/verify-email $combo');
          await _scrollAll(tester, '/verify-email $combo');
        });

        testWidgets('signed-in screens and sheets fit at $combo', (
          tester,
        ) async {
          setViewport(tester, size, textScale: scale);
          final b = await readyBackend();
          await _seed(b, theme);
          final ai = FakeAiClient()
            ..answer =
                'You spend Rs 15,000.00 a month on streaming. $_longName is '
                'your largest yearly charge.';
          await pumpOneVault(
            tester,
            b,
            extra: [
              gmailAuthorizerProvider.overrideWithValue(FakeAuthorizer()),
              httpClientProvider.overrideWithValue(FakeMailbox([]).client()),
              aiClientProvider.overrideWithValue(ai),
            ],
          );
          final router = ProviderScope.containerOf(
            tester.element(find.byType(MaterialApp)),
          ).read(routerProvider);

          // Tabs.
          for (final tab in ['/home', '/receipts', '/insights', '/settings']) {
            router.go(tab);
            await settle(tester, frames: 12);
            expect(tester.takeException(), isNull, reason: '$tab $combo');
            _collectTruncation(tester, '$tab $combo');
            await _scrollAll(tester, '$tab $combo');
          }

          // Pushed screens.
          final routes = <(String, Object?)>[
            (SubRoutes.list, null),
            (SubRoutes.detail('long'), null),
            (SubRoutes.detail('trial'), null),
            (SubRoutes.detail('paused'), null),
            (SubRoutes.detail('cancelled'), null),
            (SubRoutes.create, null),
            (SubRoutes.edit('long'), null),
            (ReceiptRoutes.review, receiptImport),
            (ReceiptRoutes.detail('r1'), null),
            (GmailRoutes.connect, null),
            (GmailRoutes.review, null),
            (AssistantRoutes.chat, null),
            (AssistantRoutes.settings, null),
            (AssistantRoutes.cancel('long'), null),
            (SettingsRoutes.deleteAccount, null),
            (SubRoutes.notifications, null),
            (ReportRoutes.monthly, null),
            (SubRoutes.archived, null),
            (SubRoutes.categories, null),
          ];
          for (final (route, extra) in routes) {
            router.go('/home');
            await settle(tester, frames: 5);
            unawaited(router.push(route, extra: extra));
            await settle(tester, frames: 12);
            expect(tester.takeException(), isNull, reason: '$route $combo');
            expect(
              router.routerDelegate.currentConfiguration.last.matchedLocation,
              route,
              reason: 'navigated to $route',
            );
            _collectTruncation(tester, '$route $combo');
            await _scrollAll(tester, '$route $combo');
            if (route == AssistantRoutes.chat) {
              final input = find.byType(TextField);
              if (input.evaluate().isNotEmpty) {
                await tester.enterText(input.first, 'What do I spend most on?');
                await tester.testTextInput.receiveAction(TextInputAction.send);
                await settle(tester, frames: 12);
                expect(tester.takeException(), isNull, reason: 'chat $combo');
                _collectTruncation(tester, 'chat answer $combo');
              }
            }
            if (route == ReceiptRoutes.review) {
              router.pop();
              await settle(tester, frames: 5);
              final discard = find.text('Discard');
              if (discard.evaluate().isNotEmpty) {
                await tester.tap(discard.last);
                await settle(tester, frames: 5);
              }
            }
          }

          // Bottom sheets: Add, and the Settings pickers.
          router.go('/home');
          await settle(tester, frames: 8);
          await tester.tap(find.byKey(const Key('nav-add')));
          await settle(tester, frames: 12);
          expect(tester.takeException(), isNull, reason: 'Add sheet $combo');
          expect(find.byKey(const Key('add-manual')), findsOneWidget);
          _collectTruncation(tester, 'Add sheet $combo');
          await _scrollAll(tester, 'Add sheet $combo');
          Navigator.of(tester.element(find.byKey(const Key('add-manual'))))
              .pop();
          await settle(tester, frames: 8);

          router.go('/settings');
          await settle(tester, frames: 8);
          for (final row in [
            'Theme',
            'Currency',
            'Default view',
            'Reminder settings',
          ]) {
            final vertical = find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            );
            // The tab keeps its scroll offset: return to the top first.
            for (var i = 0; i < 6; i++) {
              await tester.drag(
                vertical.first,
                const Offset(0, 600),
                warnIfMissed: false,
              );
              await settle(tester, frames: 2);
            }
            await tester.scrollUntilVisible(
              find.widgetWithText(OvRow, row),
              150,
              scrollable: vertical.first,
            );
            await settle(tester, frames: 4);
            await tester.tap(find.widgetWithText(OvRow, row));
            await settle(tester, frames: 12);
            expect(tester.takeException(), isNull, reason: '$row sheet $combo');
            _collectTruncation(tester, '$row sheet $combo');
            await _scrollAll(tester, '$row sheet $combo');
            final ctx = tester.element(find.byType(BottomSheet).last);
            Navigator.of(ctx).pop();
            await settle(tester, frames: 8);
          }
          expect(
            GoRouter.of(tester.element(find.byType(Scaffold).first)),
            isNotNull,
          );
        });
      }
    }
  }

  test('no text is cut off anywhere in the matrix', () {
    expect(_truncated, isEmpty, reason: _truncated.join('\n'));
  });
}
