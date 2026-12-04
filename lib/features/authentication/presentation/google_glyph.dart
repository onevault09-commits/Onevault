import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Simplified four-colour "G" mark for the Google sign-in button, drawn
/// with arcs (no bundled bitmap).
class GoogleGlyph extends StatelessWidget {
  const GoogleGlyph({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _GPainter()),
    ),
  );
}

class _GPainter extends CustomPainter {
  const _GPainter();

  static const _blue = Color(0xFF4285F4);
  static const _green = Color(0xFF34A853);
  static const _yellow = Color(0xFFFBBC05);
  static const _red = Color(0xFFEA4335);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = s * 0.2;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (s - stroke) / 2,
    );
    Paint p(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    const d = math.pi / 180;
    canvas.drawArc(rect, -40 * d, 85 * d, false, p(_blue));
    canvas.drawArc(rect, 45 * d, 90 * d, false, p(_green));
    canvas.drawArc(rect, 135 * d, 90 * d, false, p(_yellow));
    canvas.drawArc(rect, 225 * d, 95 * d, false, p(_red));
    canvas.drawRect(
      Rect.fromLTWH(s / 2, s / 2 - stroke / 2, s / 2 - stroke * 0.05, stroke),
      Paint()..color = _blue,
    );
  }

  @override
  bool shouldRepaint(_GPainter oldDelegate) => false;
}
