import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/core/widgets/ov_brand.dart';

import '../helpers/real_fonts.dart';
import '../helpers/test_app.dart';

/// Welcome screen fit: real fonts, with the phone's status bar and
/// 3-button navigation bar taking space (the tallest system bars).
void main() {
  setUpAll(loadRealFonts);

  Future<void> pumpWelcome(WidgetTester tester, Size size, double scale) async {
    setViewport(tester, size, textScale: scale);
    // Status bar 24dp, 3-button navigation 48dp (device pixel ratio 3).
    tester.view.padding = const FakeViewPadding(top: 72, bottom: 144);
    tester.view.viewPadding = const FakeViewPadding(top: 72, bottom: 144);
    final b = await testBackend();
    await pumpOneVault(tester, b);
  }

  ScrollPosition position(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('welcome-scroll')),
          matching: find.byType(Scrollable),
        ),
      )
      .position;

  for (final (name, size) in [('A16', a16Size), ('360 wide', smallSize)]) {
    testWidgets('$name at normal text: fits without scrolling, centred brand, '
        'three buttons visible', (tester) async {
      await pumpWelcome(tester, size, 1.0);
      expect(position(tester).maxScrollExtent, 0, reason: 'no scrolling');
      final mark = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('welcome-brand')),
          matching: find.byType(OvRingsMark),
        ),
      );
      final word = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('welcome-brand')),
          matching: find.byType(OvWordmark),
        ),
      );
      final centre = (mark.left + word.right) / 2;
      expect(centre, moreOrLessEquals(size.width / 2, epsilon: 1.5));
      for (final k in [
        'welcome-google',
        'welcome-create-account',
        'welcome-sign-in',
      ]) {
        final r = tester.getRect(find.byKey(Key(k)));
        expect(r.bottom, lessThanOrEqualTo(size.height - 48), reason: k);
        expect(find.byKey(Key(k)).hitTestable(), findsOneWidget, reason: k);
      }
      expect(tester.takeException(), isNull);
    });

    for (final scale in [1.3, 1.5, 2.0]) {
      testWidgets(
        '$name at text x$scale: no clipping; scrolls only if needed',
        (tester) async {
          await pumpWelcome(tester, size, scale);
          expect(tester.takeException(), isNull);
          final terms = find.text('Terms and Privacy Policy');
          await tester.scrollUntilVisible(
            terms,
            200,
            scrollable: find.descendant(
              of: find.byKey(const Key('welcome-scroll')),
              matching: find.byType(Scrollable),
            ),
          );
          expect(terms.hitTestable(), findsOneWidget, reason: 'reachable');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
