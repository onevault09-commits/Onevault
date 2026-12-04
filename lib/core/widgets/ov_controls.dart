import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/ov_theme.dart';
import '../theme/tokens.dart';

/// Large outlined pill with a leading glyph and trailing arrow, as used on
/// the welcome screen ("Continue with Google  ->").
class OvPillButton extends StatelessWidget {
  const OvPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? leading;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final enabled = onPressed != null && !loading;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: c.background,
        shape: StadiumBorder(side: BorderSide(color: c.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpace.xxl,
                vertical: OvSpace.md,
              ),
              child: Row(
                children: [
                  if (leading != null) ...[
                    SizedBox(width: 24, height: 24, child: leading),
                    const SizedBox(width: OvSpace.xl),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: enabled ? c.textPrimary : c.textMuted,
                      ),
                    ),
                  ),
                  if (loading)
                    const OvDotsLoader(size: 5)
                  else
                    Icon(Icons.arrow_forward, color: c.textPrimary, size: 22),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Primary filled action with an inline loading state.
class OvPrimaryButton extends StatelessWidget {
  const OvPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return FilledButton(
      onPressed: loading ? null : onPressed,
      child: loading
          ? OvDotsLoader(size: 5, color: c.textMuted)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20),
                  const SizedBox(width: OvSpace.sm),
                ],
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
    );
  }
}

/// Secondary outlined action.
class OvSecondaryButton extends StatelessWidget {
  const OvSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final fg = destructive ? c.accentText : c.textPrimary;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: fg,
        side: BorderSide(color: destructive ? c.accent : c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20),
            const SizedBox(width: OvSpace.sm),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}

/// Three pulsing dots: the OneVault loading indicator.
class OvDotsLoader extends StatefulWidget {
  const OvDotsLoader({super.key, this.size = 7, this.color});

  final double size;
  final Color? color;

  @override
  State<OvDotsLoader> createState() => _OvDotsLoaderState();
}

class _OvDotsLoaderState extends State<OvDotsLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? OvColors.of(context).textPrimary;
    return Semantics(
      label: 'Loading',
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.size * 0.4),
                child: Opacity(
                  opacity: _opacity(i),
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  double _opacity(int i) {
    final t = (_c.value * 3 - i) % 3;
    return t < 1 ? 1 - 0.7 * t : 0.3;
  }
}

/// Centred loading state.
class OvLoadingView extends StatelessWidget {
  const OvLoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const OvDotsLoader(),
          if (message != null) ...[
            const SizedBox(height: OvSpace.lg),
            Text(message!, style: OvType.mono(c.textSecondary, size: 13)),
          ],
        ],
      ),
    );
  }
}

/// Empty or error state with a geometric icon and optional action.
class OvMessageView extends StatelessWidget {
  const OvMessageView({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    // Scrolls when the space is short (small screens, large text), so an
    // empty/error state never overflows.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(OvSpace.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: isError ? c.accent : c.border),
            ),
            child: Icon(icon, color: isError ? c.accent : c.textSecondary),
          ),
          const SizedBox(height: OvSpace.lg),
          Text(title, style: t.titleMedium, textAlign: TextAlign.center),
          if (body != null) ...[
            const SizedBox(height: OvSpace.sm),
            Text(
              body!,
              style: t.bodyMedium?.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: OvSpace.xl),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
              child: OvSecondaryButton(
                label: actionLabel!,
                onPressed: onAction,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Secondary screen scaffold: back arrow, spaced title, content.
class OvSubpageScaffold extends StatelessWidget {
  const OvSubpageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.bottom,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    // Titles may wrap to two lines with large text; the bar grows with the
    // text scale instead of cutting the title off.
    final line = MediaQuery.textScalerOf(context).scale(13) * 1.5;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: line * 2 + OvSpace.lg > kToolbarHeight
            ? line * 2 + OvSpace.lg
            : kToolbarHeight,
        title: Text(title.toUpperCase(), maxLines: 2, softWrap: true),
        actions: actions,
        leading: Navigator.of(context).canPop()
            ? IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null,
      ),
      body: SafeArea(top: false, bottom: bottom == null, child: body),
      bottomNavigationBar: bottom == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpace.gutter,
                  OvSpace.sm,
                  OvSpace.gutter,
                  OvSpace.md,
                ),
                child: bottom,
              ),
            ),
    );
  }
}

/// Shows a themed snackbar. Errors get the accent outline.
void showOvSnack(BuildContext context, String message, {bool error = false}) {
  final c = OvColors.of(context);
  if (error) HapticFeedback.lightImpact();
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: error
              ? TextStyle(
                  color: c.textPrimary,
                  fontFamily: OvFonts.ui,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                )
              : null,
        ),
        backgroundColor: error ? c.surfaceAlt : null,
        shape: error
            ? RoundedRectangleBorder(
                borderRadius: OvRadius.mdAll,
                side: BorderSide(color: c.accent),
              )
            : null,
        showCloseIcon: error,
        closeIconColor: c.textPrimary,
      ),
    );
}

/// Confirmation dialog. Returns true when the user confirms.
Future<bool> confirmOv(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final c = OvColors.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: TextButton.styleFrom(
            foregroundColor: destructive ? c.accentText : c.textPrimary,
          ),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}
