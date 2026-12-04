import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/core/widgets/ov_surfaces.dart';

import '../helpers/test_app.dart';

void main() {
  for (final wrap in [true, false]) {
    testWidgets('pills shrink-wrap their label (wrap=$wrap)', (tester) async {
      setViewport(tester, a16Size);
      await pumpThemed(
        tester,
        Scaffold(
          body: OvPillTabs<String>(
            options: const ['Weekly', 'Monthly', 'Quarterly'],
            selected: 'Monthly',
            labelOf: (s) => s,
            onSelected: (_) {},
            wrap: wrap,
          ),
        ),
      );
      for (final label in ['Weekly', 'Monthly', 'Quarterly']) {
        final pill = find.ancestor(
          of: find.text(label),
          matching: find.byType(AnimatedContainer),
        );
        final width = tester.getSize(pill).width;
        expect(width, lessThan(200), reason: '$label pill is $width wide');
        expect(width, greaterThanOrEqualTo(84));
      }
      if (wrap) {
        // Several pills share the first row instead of stacking.
        final y1 = tester.getTopLeft(find.text('Weekly')).dy;
        final y2 = tester.getTopLeft(find.text('Monthly')).dy;
        expect(y1, y2);
      }
    });
  }
}
