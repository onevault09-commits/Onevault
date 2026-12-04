import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/ov_theme.dart';
import '../theme/tokens.dart';

/// Signature of the handler invoked by the central Add action.
typedef AddActionHandler = void Function(BuildContext context);

/// Main shell: four tab branches plus the central Add action.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell, required this.onAdd});

  final StatefulNavigationShell shell;
  final AddActionHandler onAdd;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: OvBottomNav(
        index: shell.currentIndex,
        onSelect: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
        onAdd: () => onAdd(context),
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _items = [
  _NavItem('HOME', Icons.home_outlined, Icons.home),
  _NavItem('RECEIPTS', Icons.receipt_long_outlined, Icons.receipt_long),
  _NavItem('INSIGHTS', Icons.bar_chart_outlined, Icons.bar_chart),
  _NavItem('SETTINGS', Icons.settings_outlined, Icons.settings),
];

/// Five-position bottom navigation: Home, Receipts, Add, Insights, Settings.
class OvBottomNav extends StatelessWidget {
  const OvBottomNav({
    super.key,
    required this.index,
    required this.onSelect,
    required this.onAdd,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    Widget item(int i) => Expanded(
      child: _NavButton(
        item: _items[i],
        selected: index == i,
        onTap: () => onSelect(i),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.background,
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpace.sm,
            vertical: OvSpace.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              item(0),
              item(1),
              Expanded(child: _AddButton(onTap: onAdd)),
              item(2),
              item(3),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final color = selected ? c.textPrimary : c.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label.toLowerCase(),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: selected ? c.surfaceAlt : const Color(0x00000000),
          borderRadius: OvRadius.lgAll,
          child: Tooltip(
            message: item.label,
            excludeFromSemantics: true,
            child: InkWell(
              borderRadius: OvRadius.lgAll,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: OvSpace.sm),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      selected ? item.selectedIcon : item.icon,
                      color: color,
                      size: 24,
                    ),
                    const SizedBox(height: 4),
                    // Like Flutter's NavigationBar, nav labels scale up to
                    // 1.3x: each sits under its icon in a fifth of the screen
                    // and cannot wrap a single word. Long-press shows the
                    // label at full size (tooltip); TalkBack reads it in full.
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          item.label,
                          key: Key('nav-label-${item.label}'),
                          maxLines: 1,
                          softWrap: false,
                          style: OvType.mono(
                            color,
                            size: 10.5,
                          ).copyWith(letterSpacing: 0.6),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: selected
                            ? c.textPrimary
                            : const Color(0x00000000),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Center(
      heightFactor: 1,
      child: Semantics(
        button: true,
        label: 'Add',
        hint: 'Add a subscription or receipt',
        excludeSemantics: true,
        child: InkResponse(
          key: const Key('nav-add'),
          onTap: onTap,
          radius: 34,
          child: SizedBox(
            width: 62,
            height: 62,
            child: CustomPaint(
              painter: _DashedCirclePainter(c.textSecondary),
              child: Icon(Icons.add, size: 30, color: c.textPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedCirclePainter extends CustomPainter {
  _DashedCirclePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final r = size.shortestSide / 2 - 1;
    final center = size.center(Offset.zero);
    const dashes = 36;
    const sweep = 2 * math.pi / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        i * sweep,
        sweep * 0.55,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedCirclePainter old) => old.color != color;
}
