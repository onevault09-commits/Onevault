import 'package:material_ui/material_ui.dart';

/// Width of [text] laid out on one line with [style] at the context's
/// text scale. Used to choose between side-by-side and stacked layouts
/// without shrinking fonts or clipping content.
double measureTextWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}
