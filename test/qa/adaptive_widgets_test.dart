import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/core/widgets/ov_charts.dart';
import 'package:onevault/core/widgets/ov_surfaces.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';

import '../helpers/real_fonts.dart';
import '../helpers/test_app.dart';

int _lines(WidgetTester tester, String text) {
  final p = tester.renderObject<RenderParagraph>(find.text(text).first);
  final boxes = p.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: text.length),
  );
  return {for (final b in boxes) b.top.round()}.length;
}

void main() {
  setUpAll(loadRealFonts);

  Future<void> pumpDonut(WidgetTester tester, String top, double scale) async {
    setViewport(tester, smallSize, textScale: scale);
    await pumpThemed(
      tester,
      Center(
        child: OvDonut(
          values: const [3, 2, 1],
          centerTop: top,
          centerBottom: '/ month',
          semanticLabel: 'chart',
        ),
      ),
    );
  }

  testWidgets('a short total sits inside the donut', (tester) async {
    await pumpDonut(tester, 'Rs 4,500', 1.0);
    expect(find.byKey(const Key('donut-labels-below')), findsNothing);
    expect(_lines(tester, 'Rs 4,500'), 1);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('a large total moves below the donut on one line (x$scale)', (
      tester,
    ) async {
      await pumpDonut(tester, 'Rs 8,333,333,325.00', scale);
      expect(find.byKey(const Key('donut-labels-below')), findsOneWidget);
      expect(_lines(tester, 'Rs 8,333,333,325.00'), 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('large text alone moves the total below the donut', (
    tester,
  ) async {
    await pumpDonut(tester, 'Rs 4,500', 2.0);
    expect(find.byKey(const Key('donut-labels-below')), findsOneWidget);
    expect(_lines(tester, 'Rs 4,500'), 1);
  });

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('welcome headline never splits a word (360 x$scale)', (
      tester,
    ) async {
      setViewport(tester, smallSize, textScale: scale);
      final b = await testBackend();
      await pumpOneVault(tester, b);
      const headline = 'ALL YOUR\nSUBSCRIPTIONS\nIN ONE PLACE';
      expect(_lines(tester, headline), 3);
      // Fully on screen (not clipped past the edge).
      expect(tester.getRect(find.text(headline)).right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Insights average never breaks inside the number (x$scale)', (
      tester,
    ) async {
      setViewport(tester, smallSize, textScale: scale);
      final b = await readyBackend();
      await b.firestore.doc('users/u1/subscriptions/a').set({
        'serviceName': 'Adobe',
        'plan': '',
        'amountMinor': 1949000,
        'currency': 'PKR',
        'interval': BillingInterval.monthly.name,
        'startDate': '2026-01-12',
        'firstBillingDate': '2026-01-12',
        'category': SubscriptionCategory.software.name,
        'status': 'active',
        'archived': false,
        'source': 'manual',
        'pendingDeletion': false,
      });
      await pumpOneVault(tester, b);
      await tester.tap(find.text('INSIGHTS'));
      await settle(tester);
      // The figure inside the "Average monthly" tile specifically.
      final avg = find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is OvCard && (w.semanticLabel ?? '').startsWith('Average'),
        ),
        matching: find.text('Rs 19,490'),
      );
      expect(avg, findsOneWidget);
      final p = tester.renderObject<RenderParagraph>(avg);
      final boxes = p.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 9),
      );
      expect({for (final b in boxes) b.top.round()}.length, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
