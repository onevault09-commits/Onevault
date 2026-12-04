import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/setup_issue.dart';
import '../../../core/widgets/setup_help_panel.dart';
import '../../../core/routing/routes.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../application/auth_actions.dart';
import 'google_glyph.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _googleBusy = false;

  /// Persistent Google configuration problem (shown until the next try).
  AppException? _googleSetup;

  Future<void> _google() async {
    setState(() {
      _googleBusy = true;
      _googleSetup = null;
    });
    try {
      await ref.read(authActionsProvider).signInWithGoogle();
    } on AppException catch (e) {
      if (!mounted || e.code == AppErrorCode.cancelled) return;
      if (e.code == AppErrorCode.notConfigured) {
        setState(() => _googleSetup = e);
      } else {
        showOvSnack(context, e.message, error: true);
      }
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          // Fills the screen exactly when the content fits (normal text):
          // the illustration and the gaps flex to absorb the difference, so
          // nothing scrolls. With large text the content is taller than the
          // screen and the page scrolls instead of clipping.
          builder: (context, constraints) => SingleChildScrollView(
            key: const Key('welcome-scroll'),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpace.gutter,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: OvSpace.lg),
                      // Logo and wordmark centred on the screen.
                      const Row(
                        key: Key('welcome-brand'),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          OvRingsMark(size: 30),
                          SizedBox(width: OvSpace.md),
                          // Shrinks to the wordmark's width (FittedWordmark would
                          // expand and push it to the left).
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: OvWordmark(size: 28),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: OvSpace.xl),
                      const Spacer(),
                      Semantics(
                        header: true,
                        label: 'All your subscriptions in one place',
                        // Display headline (like the wordmark): grows with the
                        // text size until the longest word fills the width,
                        // then fits it rather than splitting "SUBSCRIPTIONS".
                        child: ExcludeSemantics(
                          child: FittedBox(
                            key: const Key('welcome-headline'),
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              'ALL YOUR\nSUBSCRIPTIONS\nIN ONE PLACE',
                              softWrap: false,
                              style: OvType.wordmark(
                                c.textPrimary,
                                size: 38,
                              ).copyWith(height: 1.12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: OvSpace.lg),
                      Text(
                        'TRACK  /  REMEMBER  /  STAY IN CONTROL',
                        style: OvType.label(c.textSecondary, size: 11.5),
                      ),
                      const SizedBox(height: OvSpace.md),
                      // Takes the space that is left, up to 300 tall; it gives way first
                      // on short screens so the buttons never need scrolling.
                      Flexible(
                        flex: 6,
                        fit: FlexFit.loose,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 300),
                          child: const _WelcomeVisual(),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: OvSpace.md),
                      if (_googleSetup != null) ...[
                        SetupHelpPanel(
                          issue: SetupIssue.googleNotConfigured,
                          detail: SetupIssue.detailOf(_googleSetup),
                        ),
                        const SizedBox(height: OvSpace.lg),
                      ],
                      OvPillButton(
                        key: const Key('welcome-google'),
                        label: 'Continue with Google',
                        leading: const GoogleGlyph(),
                        loading: _googleBusy,
                        onPressed: _google,
                      ),
                      const SizedBox(height: OvSpace.md),
                      OvPillButton(
                        key: const Key('welcome-create-account'),
                        label: 'Create account with email',
                        leading: Icon(
                          Icons.person_add_alt_outlined,
                          color: c.textPrimary,
                        ),
                        onPressed: _googleBusy
                            ? null
                            : () => context.push(Routes.register),
                      ),
                      const SizedBox(height: OvSpace.md),
                      OvPillButton(
                        key: const Key('welcome-sign-in'),
                        label: 'Sign in with email',
                        leading: Icon(Icons.mail_outline, color: c.textPrimary),
                        onPressed: _googleBusy
                            ? null
                            : () => context.push(Routes.login),
                      ),
                      const SizedBox(height: OvSpace.lg),
                      Center(
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'By continuing, you agree to our ',
                              style: t.bodySmall,
                            ),
                            InkWell(
                              onTap: () => context.push(Routes.privacy),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Text(
                                  'Terms and Privacy Policy',
                                  style: t.bodySmall?.copyWith(
                                    color: c.textPrimary,
                                    decoration: TextDecoration.underline,
                                    decorationColor: c.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: OvSpace.md),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Original, restrained line illustration: two offset capsules with a
/// dot-matrix cluster and indicator dots.
class _WelcomeVisual extends StatelessWidget {
  const _WelcomeVisual();

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final art = CustomPaint(
      painter: _CapsulesPainter(
        line: c.textPrimary,
        faint: c.border,
        muted: c.textSecondary,
      ),
    );
    // Takes whatever height the welcome layout gives it (it reports a small
    // natural height so it never forces scrolling). The decorative side
    // labels are dropped when there is too little room for them.
    return ExcludeSemantics(
      child: _SmallIntrinsicHeight(
        height: 0,
        child: LayoutBuilder(
          builder: (context, box) {
            // Very small screens: no room for the illustration at all.
            if (box.maxHeight < 56) return const SizedBox.shrink();
            if (box.maxHeight < 160) return art;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final w in const [
                      'LESS',
                      'EXPIRIES',
                      'MORE',
                      'FREEDOM',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          w,
                          style: OvType.label(c.textSecondary, size: 10.5),
                        ),
                      ),
                    Container(width: 12, height: 1.5, color: c.textSecondary),
                    const SizedBox(height: OvSpace.lg),
                  ],
                ),
                Expanded(child: art),
                Column(
                  children: [
                    const SizedBox(height: OvSpace.sm),
                    Container(width: 3, height: 3, color: c.textPrimary),
                    const SizedBox(height: 6),
                    Container(
                      width: 3,
                      height: 3,
                      decoration: BoxDecoration(
                        border: Border.all(color: c.textSecondary, width: 0.8),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(width: 1, height: 40, color: c.textSecondary),
                    const SizedBox(height: 8),
                    Text('01', style: OvType.mono(c.textSecondary, size: 11)),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Reports a fixed natural (intrinsic) height for a child that can take any
/// height, so a flexible illustration does not inflate an [IntrinsicHeight]
/// layout. Layout itself is unchanged.
class _SmallIntrinsicHeight extends SingleChildRenderObjectWidget {
  const _SmallIntrinsicHeight({required this.height, super.child});

  final double height;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSmallIntrinsicHeight(height);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSmallIntrinsicHeight renderObject,
  ) => renderObject.height = height;
}

class _RenderSmallIntrinsicHeight extends RenderProxyBox {
  _RenderSmallIntrinsicHeight(this._height);

  double _height;
  set height(double v) {
    if (v == _height) return;
    _height = v;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicHeight(double width) => _height;

  @override
  double computeMaxIntrinsicHeight(double width) => _height;
}

class _CapsulesPainter extends CustomPainter {
  _CapsulesPainter({
    required this.line,
    required this.faint,
    required this.muted,
  });

  final Color line;
  final Color faint;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = line;
    final faintStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = faint;
    final fill = Paint()..color = line;

    // Diagonal guide lines.
    canvas.drawLine(
      Offset(0, size.height * 0.15),
      Offset(size.width, size.height * 0.95),
      faintStroke,
    );

    final w = math.min(size.width * 0.5, 150.0);
    final h = w * 2.0;

    void capsule(Offset o, Paint p) {
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(-math.pi / 5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: w * 0.62,
            height: h * 0.62,
          ),
          Radius.circular(w * 0.31),
        ),
        p,
      );
      canvas.restore();
    }

    capsule(center + Offset(-w * 0.12, h * 0.1), faintStroke..color = muted);
    capsule(center + Offset(w * 0.12, -h * 0.06), stroke);

    // Indicator dots along the front capsule axis.
    canvas.save();
    canvas.translate(center.dx + w * 0.12, center.dy - h * 0.06);
    canvas.rotate(-math.pi / 5);
    for (final y in [-h * 0.22, 0.0, h * 0.22]) {
      canvas.drawCircle(Offset(0, y), 3.2, fill);
    }
    canvas.drawLine(
      Offset(-w * 0.12, -h * 0.2),
      Offset(-w * 0.12, h * 0.2),
      Paint()
        ..color = line
        ..strokeWidth = 0.8,
    );
    canvas.restore();

    // Dot-matrix cluster.
    final dot = Paint()..color = line;
    final origin = center + Offset(-w * 0.55, -h * 0.12);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 6 - row; col++) {
        canvas.drawCircle(
          origin + Offset(col * 5.0 + row * 2.5, row * 5.0),
          1.1,
          dot,
        );
      }
    }
    canvas.drawCircle(
      center + Offset(w * 0.38, h * 0.3),
      6,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = line
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_CapsulesPainter old) =>
      old.line != line || old.faint != faint || old.muted != muted;
}
