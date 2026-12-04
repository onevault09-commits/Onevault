import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/core/routing/app_router.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/analytics/presentation/report_routes.dart';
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
import '../helpers/test_app.dart';

/// Every secondary screen at small width with 2x text, dark and light.
void main() {
  final receiptImport = ReceiptImport(
    localFile: 'missing.jpg',
    type: ReceiptFileType.jpeg,
    source: ReceiptSource.camera,
    extraction: ReceiptParser.parse(
      'Adobe Creative Cloud\nPhotography Plan (annual)\nSubtotal Rs 2,500.00\nTax Rs 400.00\n'
      'Total Rs 2,900.00\nDate 26/07/2026\nRenews 26 Jul 2027',
    ),
    usedOcr: true,
    rawText: 'Adobe ...',
  );

  for (final (size, scale, theme) in [
    (smallSize, 2.0, 'dark'),
    (smallSize, 2.0, 'light'),
    (a16Size, 1.0, 'light'),
  ]) {
    testWidgets('secondary screens fit at $size x$scale $theme', (
      tester,
    ) async {
      setViewport(tester, size, textScale: scale);
      final b = await readyBackend();
      await b.firestore.doc('users/u1').update({
        'themePreference': theme,
        'aiEnabled': true,
      });
      await b.local.setString('gmailEmail', 'me@gmail.com');
      final col = b.firestore.collection('users/u1/subscriptions');
      final netflix = await col.add({
        'serviceName': 'Adobe Creative Cloud Photography',
        'serviceId': 'adobe-creative-cloud',
        'plan': 'Photography Plan Annual',
        'amountMinor': 270000,
        'currency': 'PKR',
        'interval': 'yearly',
        'startDate': '2026-01-12',
        'firstBillingDate': '2026-01-12',
        'category': 'software',
        'status': 'active',
        'archived': false,
        'source': 'manual',
        'pendingDeletion': false,
      });
      final receipt = await b.firestore
          .collection('users/u1/receipts')
          .add(
            Receipt(
              id: '',
              merchant: 'Adobe Creative Cloud Photography',
              plan: 'Photography Plan',
              amountMinor: 290000,
              currency: 'PKR',
              date: LocalDate(2026, 7, 26),
              kind: ReceiptKind.subscription,
              source: ReceiptSource.camera,
            ).toFirestore(),
          );
      await pumpOneVault(
        tester,
        b,
        extra: [
          gmailAuthorizerProvider.overrideWithValue(FakeAuthorizer()),
          httpClientProvider.overrideWithValue(FakeMailbox([]).client()),
        ],
      );
      final router = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      ).read(routerProvider);

      final routes = <(String, Object?)>[
        ('/receipts', null),
        (ReceiptRoutes.review, receiptImport),
        (ReceiptRoutes.detail(receipt.id), null),
        (GmailRoutes.connect, null),
        (GmailRoutes.review, null),
        (AssistantRoutes.chat, null),
        (AssistantRoutes.settings, null),
        (AssistantRoutes.cancel(netflix.id), null),
        (SettingsRoutes.deleteAccount, null),
        (SubRoutes.notifications, null),
        (ReportRoutes.monthly, null),
        ('/settings', null),
        (SubRoutes.archived, null),
        (SubRoutes.categories, null),
        ('/privacy', null),
        (SubRoutes.create, null),
        (SubRoutes.edit(netflix.id), null),
      ];
      for (final (route, extra) in routes) {
        if (route.startsWith('/receipts') || route == '/settings') {
          router.go(route);
        } else {
          unawaited(router.push(route, extra: extra));
        }
        await settle(tester, frames: 12);
        expect(tester.takeException(), isNull, reason: 'on $route');
        // Guard against a silent navigation failure making this vacuous.
        expect(
          router.routerDelegate.currentConfiguration.last.matchedLocation,
          route,
          reason: 'navigated to $route',
        );
        final scrollables = find.byType(Scrollable);
        if (scrollables.evaluate().isNotEmpty) {
          for (var i = 0; i < 4; i++) {
            await tester.drag(
              scrollables.last,
              const Offset(0, -500),
              warnIfMissed: false,
            );
            await settle(tester, frames: 3);
            expect(tester.takeException(), isNull, reason: 'scrolling $route');
          }
        }
        if (route != '/receipts' && route != '/settings') {
          if (route == ReceiptRoutes.review) {
            // Leaving an unsaved review asks first; keep the file decision simple.
            router.pop();
            await settle(tester, frames: 5);
            final discard = find.text('Discard');
            if (discard.evaluate().isNotEmpty) {
              await tester.tap(discard.last);
              await settle(tester, frames: 5);
            }
          } else {
            router.pop();
            await settle(tester, frames: 5);
          }
        }
        expect(tester.takeException(), isNull, reason: 'leaving $route');
      }
    });
  }
}
