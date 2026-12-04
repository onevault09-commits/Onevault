import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/ov_theme.dart';
import '../theme/tokens.dart';
import 'text_measure.dart';

/// One bar per period; the last bar (current period) is highlighted.
class OvBarSpark extends StatelessWidget {
  const OvBarSpark({
    super.key,
    required this.values,
    required this.labels,
    this.height = 110,
    required this.semanticLabel,
  });

  final List<int> values;
  final List<String> labels;
  final double height;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          child: Column(
            children: [
              Expanded(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _BarsPainter(
                    values: values,
                    bar: c.textMuted.withValues(alpha: 0.55),
                    current: c.textPrimary,
                    guide: c.border,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final l in labels)
                    Expanded(
                      child: Text(
                        l,
                        textAlign: TextAlign.center,
                        style: OvType.mono(c.textSecondary, size: 11),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.bar,
    required this.current,
    required this.guide,
  });

  final List<int> values;
  final Color bar;
  final Color current;
  final Color guide;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final maxV = values.fold<int>(0, (a, b) => a > b ? a : b);
    final slot = size.width / values.length;
    final barW = slot * 0.36;
    final guidePaint = Paint()
      ..color = guide
      ..strokeWidth = 1;
    // Dotted base line.
    for (var x = 0.0; x < size.width; x += 4) {
      canvas.drawLine(
        Offset(x, size.height - 0.5),
        Offset(x + 1.5, size.height - 0.5),
        guidePaint,
      );
    }
    for (var i = 0; i < values.length; i++) {
      final cx = slot * i + slot / 2;
      // Dotted vertical guide.
      for (var y = 0.0; y < size.height; y += 5) {
        canvas.drawLine(Offset(cx, y), Offset(cx, y + 1.5), guidePaint);
      }
      final h = maxV == 0 ? 2.0 : (values[i] / maxV) * (size.height - 4) + 2;
      canvas.drawRect(
        Rect.fromLTWH(cx - barW / 2, size.height - h, barW, h),
        Paint()..color = i == values.length - 1 ? current : bar,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.values != values || old.bar != bar || old.current != current;
}

/// Monochrome donut. Slices differ by tone and dot texture (colour is never
/// the only signal); the legend beside it carries names and values.
class OvDonut extends StatelessWidget {
  const OvDonut({
    super.key,
    required this.values,
    required this.centerTop,
    required this.centerBottom,
    required this.semanticLabel,
    this.size = 150,
  });

  final List<int> values;
  final String centerTop;
  final String centerBottom;
  final String semanticLabel;
  final double size;

  /// Tone for slice [i] (shared with legends).
  static Color tone(OvColors c, int i) {
    const alphas = [1.0, 0.72, 0.5, 0.34, 0.22];
    return c.textPrimary.withValues(alpha: alphas[i % alphas.length]);
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final topStyle = OvType.mono(
      c.textPrimary,
      size: 13,
      weight: FontWeight.w500,
    );
    final bottomStyle = OvType.mono(c.textSecondary, size: 11);
    // The hole is ~68% of the diameter. Large amounts or large text that
    // would not fit on one line inside it move below the ring instead of
    // wrapping into (and overflowing) the circle.
    final inner = size * 0.6;
    final fitsInside =
        measureTextWidth(context, centerTop, topStyle) <= inner &&
        measureTextWidth(context, centerBottom, bottomStyle) <= inner &&
        MediaQuery.textScalerOf(context).scale(13) <= 20;
    final labels = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(centerTop, style: topStyle, textAlign: TextAlign.center),
        Text(centerBottom, style: bottomStyle, textAlign: TextAlign.center),
      ],
    );
    final ring = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _DonutPainter(values: values, colors: c),
        child: fitsInside ? Center(child: labels) : null,
      ),
    );
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: fitsInside
            ? ring
            : Column(
                key: const Key('donut-labels-below'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  ring,
                  const SizedBox(height: OvSpace.sm),
                  labels,
                ],
              ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.values, required this.colors});
  final List<int> values;
  final OvColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<int>(0, (a, b) => a + b);
    final stroke = size.shortestSide * 0.16;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.shortestSide - stroke) / 2,
    );
    if (total <= 0) {
      canvas.drawArc(
        rect,
        0,
        6.2832,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = colors.border,
      );
      return;
    }
    var start = -1.5708;
    for (var i = 0; i < values.length; i++) {
      final sweep = 6.2832 * values[i] / total;
      if (sweep <= 0) continue;
      canvas.drawArc(
        rect,
        start,
        sweep - 0.03,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = OvDonut.tone(colors, i),
      );
      // Dot texture on alternate slices as a second, non-colour cue.
      if (i.isOdd) {
        final dot = Paint()..color = colors.background;
        final r = rect.width / 2;
        for (var a = start + 0.08; a < start + sweep - 0.08; a += 0.16) {
          final p = rect.center + Offset(r * _cos(a), r * _sin(a));
          canvas.drawCircle(p, 1.2, dot);
        }
      }
      start += sweep;
    }
  }

  static double _cos(double a) => math.cos(a);
  static double _sin(double a) => math.sin(a);

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.values != values || old.colors != colors;
}

/// Dotted trend line with filled last point, used for spending trends.
class OvTrendLine extends StatelessWidget {
  const OvTrendLine({
    super.key,
    required this.values,
    required this.labels,
    required this.lastLabel,
    required this.semanticLabel,
    this.height = 140,
  });

  final List<int> values;
  final List<String> labels;
  final String lastLabel;
  final String semanticLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          child: Column(
            children: [
              Expanded(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _TrendPainter(
                    values: values,
                    colors: c,
                    lastLabel: lastLabel,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final l in labels)
                    Expanded(
                      child: Text(
                        l,
                        textAlign: TextAlign.center,
                        style: OvType.mono(c.textSecondary, size: 11),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.values,
    required this.colors,
    required this.lastLabel,
  });
  final List<int> values;
  final OvColors colors;
  final String lastLabel;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final maxV = values.fold<int>(1, (a, b) => a > b ? a : b);
    final slot = size.width / values.length;
    const top = 26.0;
    final usable = size.height - top - 6;
    Offset pointAt(int i) =>
        Offset(slot * i + slot / 2, top + usable - (values[i] / maxV) * usable);
    final guide = Paint()
      ..color = colors.border
      ..strokeWidth = 1;
    for (var i = 0; i < values.length; i++) {
      final x = slot * i + slot / 2;
      for (var y = top; y < size.height; y += 5) {
        canvas.drawLine(Offset(x, y), Offset(x, y + 1.5), guide);
      }
    }
    final line = Paint()
      ..color = colors.textPrimary
      ..strokeWidth = 1.4;
    for (var i = 0; i < values.length - 1; i++) {
      final a = pointAt(i);
      final b = pointAt(i + 1);
      final d = b - a;
      final len = d.distance;
      for (var t = 0.0; t < len; t += 5) {
        final p1 = a + d * (t / len);
        final p2 = a + d * ((t + 2.5).clamp(0, len) / len);
        canvas.drawLine(p1, p2, line);
      }
    }
    for (var i = 0; i < values.length; i++) {
      final last = i == values.length - 1;
      canvas.drawCircle(
        pointAt(i),
        last ? 4.5 : 3,
        Paint()..color = colors.textPrimary,
      );
    }
    // Value bubble for the latest point.
    final tp = TextPainter(
      text: TextSpan(
        text: lastLabel,
        style: OvType.mono(colors.textPrimary, size: 11),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final p = pointAt(values.length - 1);
    final box = Rect.fromLTWH(
      (p.dx - tp.width - 14).clamp(0, size.width - tp.width - 12),
      (p.dy - 26).clamp(0, size.height - 20),
      tp.width + 12,
      20,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(6)),
      Paint()..color = colors.surfaceAlt,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = colors.border,
    );
    tp.paint(canvas, Offset(box.left + 6, box.top + 3));
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.values != values ||
      old.colors != colors ||
      old.lastLabel != lastLabel;
}
