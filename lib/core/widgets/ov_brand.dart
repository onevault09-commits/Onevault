import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/ov_theme.dart';
import '../theme/tokens.dart';

/// The dot-matrix ONEVAULT wordmark.
class OvWordmark extends StatelessWidget {
  const OvWordmark({super.key, this.size = 34, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Semantics(
      header: true,
      label: 'OneVault',
      child: ExcludeSemantics(
        child: Text(
          'ONEVAULT',
          style: OvType.wordmark(color ?? c.textPrimary, size: size),
          maxLines: 1,
          softWrap: false,
        ),
      ),
    );
  }
}

/// Two overlapping dotted rings: OneVault's geometric mark. Optionally shows
/// a small red status dot (e.g. pending review items).
class OvRingsMark extends StatelessWidget {
  const OvRingsMark({super.key, this.size = 44, this.showDot = false});

  final double size;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return SizedBox(
      width: size * 1.6,
      height: size,
      child: CustomPaint(
        painter: _RingsPainter(
          color: c.textPrimary,
          dot: showDot ? c.accent : null,
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter({required this.color, this.dot});

  final Color color;
  final Color? dot;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height / 2 - 1;
    final paint = Paint()..color = color;
    final dotR = math.max(0.9, size.height / 44);
    for (final cx in [r + 1, size.width - r - 1]) {
      final count = (2 * math.pi * r / (dotR * 4.2)).floor();
      for (var i = 0; i < count; i++) {
        final a = 2 * math.pi * i / count;
        canvas.drawCircle(
          Offset(cx + r * math.cos(a), size.height / 2 + r * math.sin(a)),
          dotR,
          paint,
        );
      }
    }
    if (dot != null) {
      canvas.drawCircle(
        Offset(size.width - dotR * 3, dotR * 3),
        size.height * 0.1,
        Paint()..color = dot!,
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.color != color || old.dot != dot;
}

/// Page header used by the main tabs: wordmark, spaced subtitle and a short
/// dash, with optional trailing actions.
class OvPageHeader extends StatelessWidget {
  const OvPageHeader({
    super.key,
    required this.subtitle,
    this.actions = const [],
    this.subtitleLines,
  });

  final String subtitle;
  final List<Widget> actions;

  /// Optional multi-line subtitle (Home shows "SUBSCRIPTIONS / UNDER CONTROL").
  final List<String>? subtitleLines;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final lines = subtitleLines ?? [subtitle];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OvSpace.gutter,
        OvSpace.lg,
        OvSpace.md,
        OvSpace.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FittedWordmark(),
                const SizedBox(height: OvSpace.md),
                for (final l in lines)
                  Text(
                    l.toUpperCase(),
                    style: OvType.label(c.textSecondary, size: 13),
                  ),
                const SizedBox(height: OvSpace.sm),
                Container(width: 16, height: 1.5, color: c.textSecondary),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// Wordmark that shrinks on very narrow screens instead of overflowing.
class FittedWordmark extends StatelessWidget {
  const FittedWordmark({super.key, this.size = 38});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: OvWordmark(size: size),
      ),
    );
  }
}

/// Uppercase, letter-spaced section label with an optional trailing action
/// ("See all >").
class OvSectionLabel extends StatelessWidget {
  const OvSectionLabel(
    this.text, {
    super.key,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(
      OvSpace.gutter,
      OvSpace.xl,
      OvSpace.sm,
      OvSpace.sm,
    ),
  });

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                text.toUpperCase(),
                style: OvType.label(c.textPrimary, size: 13),
              ),
            ),
          ),
          if (actionLabel != null)
            OvTextAction(label: actionLabel!, onTap: onAction),
        ],
      ),
    );
  }
}

/// Small "Label >" link used in card headers.
class OvTextAction extends StatelessWidget {
  const OvTextAction({super.key, required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: OvRadius.smAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: OvTouch.min),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: OvSpace.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: OvType.mono(c.textSecondary, size: 13)),
                if (onTap != null)
                  Icon(Icons.chevron_right, size: 18, color: c.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
