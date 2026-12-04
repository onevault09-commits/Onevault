import 'package:material_ui/material_ui.dart';

import '../theme/ov_theme.dart';
import '../theme/tokens.dart';

/// Thin-bordered surface. Not every element should be wrapped in one.
class OvCard extends StatelessWidget {
  const OvCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(OvSpace.lg),
    this.onTap,
    this.semanticLabel,
    this.highlighted = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;

  /// Draws a stronger border (used for warnings or selected states).
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final content = Padding(padding: padding, child: child);
    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticLabel,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: OvRadius.mdAll,
          side: BorderSide(color: highlighted ? c.accent : c.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}

/// A group of rows inside one bordered surface, separated by hairlines
/// (Settings style).
class OvGroup extends StatelessWidget {
  const OvGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        items.add(
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 64,
              end: OvSpace.lg,
            ),
            child: Divider(color: c.border, height: 1),
          ),
        );
      }
      items.add(children[i]);
    }
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: OvRadius.mdAll,
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: items),
    );
  }
}

/// Settings-style row: geometric icon, title, subtitle, chevron.
class OvRow extends StatelessWidget {
  const OvRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final theme = Theme.of(context);
    final titleColor = destructive ? c.accentText : c.textPrimary;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpace.lg,
            vertical: OvSpace.md,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 24,
                color: destructive ? c.accent : c.textPrimary,
              ),
              const SizedBox(width: OvSpace.xl),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: titleColor,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: OvType.mono(c.textSecondary, size: 12.5),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: OvSpace.sm),
              trailing ??
                  (onTap != null
                      ? Icon(Icons.chevron_right, color: c.textSecondary)
                      : const SizedBox.shrink()),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal pill filter bar (Monthly / 3 Months / ...). The selected pill
/// is the inverse fill; selection is also announced to screen readers.
class OvPillTabs<T> extends StatelessWidget {
  const OvPillTabs({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.labelOf,
    this.padding = const EdgeInsets.symmetric(horizontal: OvSpace.gutter),
    this.wrap = false,
  });

  final EdgeInsetsGeometry padding;

  /// Lay options out in wrapping rows instead of a horizontal scroller
  /// (used in forms so no option is hidden off-screen).
  final bool wrap;
  final List<T> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final String Function(T) labelOf;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    Widget pill(T o) => Padding(
      padding: const EdgeInsetsDirectional.only(end: OvSpace.sm),
      child: Semantics(
        selected: o == selected,
        button: true,
        child: InkWell(
          borderRadius: OvRadius.pillAll,
          onTap: () => onSelected(o),
          child: AnimatedContainer(
            duration: OvMotion.of(context, OvMotion.fast),
            constraints: const BoxConstraints(minHeight: 44, minWidth: 84),
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpace.lg,
              vertical: OvSpace.sm,
            ),
            decoration: BoxDecoration(
              color: o == selected ? c.inverse : c.surface,
              borderRadius: OvRadius.pillAll,
              border: Border.all(color: o == selected ? c.inverse : c.border),
            ),
            // Shrink-wrap: a Container with `alignment` would expand to the
            // full width inside a Wrap.
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                labelOf(o),
                style: OvType.mono(
                  o == selected ? c.onInverse : c.textPrimary,
                  size: 13,
                  weight: o == selected ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (wrap) {
      return Padding(
        padding: padding,
        child: Wrap(
          runSpacing: OvSpace.sm,
          children: [for (final o in options) pill(o)],
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(children: [for (final o in options) pill(o)]),
    );
  }
}

/// Small rounded tag (e.g. a category under a receipt).
class OvTag extends StatelessWidget {
  const OvTag(this.text, {super.key, this.accent = false});

  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: accent ? c.accent.withValues(alpha: 0.14) : c.surfaceAlt,
        borderRadius: OvRadius.smAll,
        border: accent ? Border.all(color: c.accent) : null,
      ),
      child: Text(
        text,
        style: OvType.mono(accent ? c.accentText : c.textPrimary, size: 11.5),
      ),
    );
  }
}

/// Square, monochrome initials avatar used for services without a logo.
/// Brand logos are intentionally not bundled (trademarks); a neutral
/// monogram keeps the interface consistent.
class OvMonogram extends StatelessWidget {
  const OvMonogram({super.key, required this.text, this.size = 52});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final initials = _initials(text);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surfaceAlt,
          borderRadius: BorderRadius.circular(size * 0.24),
          border: Border.all(color: c.border),
        ),
        child: Text(
          initials,
          style: OvType.wordmark(c.textPrimary, size: size * 0.38),
        ),
      ),
    );
  }

  static String _initials(String s) {
    final words = s
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      final w = words.first;
      return w.substring(0, w.length >= 2 ? 2 : 1).toUpperCase();
    }
    return (words[0][0] + words[1][0]).toUpperCase();
  }
}

/// Urgency marker used wherever a date needs attention: a small red dot
/// followed by red mono text. Colour is never the only signal (the dot and
/// wording carry meaning too).
class OvUrgentText extends StatelessWidget {
  const OvUrgentText(
    this.text, {
    super.key,
    required this.urgent,
    this.size = 12.5,
    this.align = TextAlign.end,
    this.color,
  });

  final String text;
  final bool urgent;
  final double size;
  final TextAlign align;

  /// Colour when not urgent (defaults to secondary text).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (urgent) ...[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            text,
            textAlign: align,
            style: OvType.mono(
              urgent ? c.accentText : (color ?? c.textSecondary),
              size: size,
            ),
          ),
        ),
      ],
    );
  }
}
