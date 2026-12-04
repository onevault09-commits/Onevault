import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/currencies.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../domain/user_profile.dart';

String themeLabel(ThemePreference t) => switch (t) {
  ThemePreference.dark => 'Dark',
  ThemePreference.light => 'Light',
  ThemePreference.system => 'System',
};

String leadLabel(int days) => switch (days) {
  0 => 'On the day',
  1 => '1 day before',
  _ => '$days days before',
};

/// Bottom sheet listing supported currencies.
Future<String?> pickCurrency(BuildContext context, String current) {
  final c = OvColors.of(context);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpace.gutter,
              0,
              OvSpace.gutter,
              OvSpace.sm,
            ),
            child: Text(
              'CURRENCY',
              style: OvType.label(c.textPrimary, size: 13),
            ),
          ),
          for (final cur in Currencies.all)
            ListTile(
              minTileHeight: 56,
              title: Text(cur.name),
              subtitle: Text(
                '${cur.code} · ${cur.symbol}',
                style: OvType.mono(c.textSecondary, size: 12.5),
              ),
              trailing: cur.code == current
                  ? Icon(
                      Icons.check,
                      color: c.textPrimary,
                      semanticLabel: 'Selected',
                    )
                  : null,
              onTap: () => Navigator.of(ctx).pop(cur.code),
            ),
        ],
      ),
    ),
  );
}

/// Same day / 1 / 3 / 7 / custom reminder lead-time selector.
class LeadDaysSelector extends StatelessWidget {
  const LeadDaysSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int> onChanged;

  static const presets = [0, 1, 3, 7];

  @override
  Widget build(BuildContext context) {
    final isCustom = !presets.contains(value);
    final options = [...presets, -1];
    return OvPillTabs<int>(
      options: options,
      selected: isCustom ? -1 : value,
      padding: EdgeInsets.zero,
      // Wrap so "Custom" is never hidden off-screen.
      wrap: true,
      labelOf: (v) => switch (v) {
        0 => 'Same day',
        1 => '1 day',
        -1 => isCustom ? '$value days' : 'Custom',
        _ => '$v days',
      },
      onSelected: (v) async {
        if (v >= 0) {
          onChanged(v);
          return;
        }
        final custom = await _askCustom(context, isCustom ? value : 14);
        if (custom != null) onChanged(custom);
      },
    );
  }

  Future<int?> _askCustom(BuildContext context, int initial) => showDialog<int>(
    context: context,
    builder: (_) => _CustomLeadDialog(initial: initial),
  );
}

/// Owns its text controller, so the controller lives exactly as long as the
/// dialog (including its exit animation). Disposing it when the dialog's
/// future completed caused "TextEditingController used after being
/// disposed" while the dialog was still animating out.
class _CustomLeadDialog extends StatefulWidget {
  const _CustomLeadDialog({required this.initial});
  final int initial;

  @override
  State<_CustomLeadDialog> createState() => _CustomLeadDialogState();
}

class _CustomLeadDialogState extends State<_CustomLeadDialog> {
  late final _controller = TextEditingController(text: '${widget.initial}');
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final v = int.tryParse(_controller.text.trim());
    if (v == null || v < 0 || v > UserProfile.reminderLeadMax) {
      setState(
        () => _error =
            'Enter a whole number from 0 to ${UserProfile.reminderLeadMax}.',
      );
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Custom reminder'),
    content: TextField(
      key: const Key('custom-lead-input'),
      controller: _controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(2),
      ],
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(
        labelText: 'Days before (0–${UserProfile.reminderLeadMax})',
        errorText: _error,
        errorMaxLines: 2,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      TextButton(
        key: const Key('custom-lead-save'),
        onPressed: _save,
        child: const Text('Save'),
      ),
    ],
  );
}

/// Lead-time sheet used by Settings and Notifications. Scrolls, so it never
/// overflows on small screens or with large text.
Future<int?> pickLeadDays(BuildContext context, int current) {
  final c = OvColors.of(context);
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      var value = current;
      return StatefulBuilder(
        builder: (ctx, setState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              OvSpace.gutter,
              OvSpace.lg,
              OvSpace.gutter,
              OvSpace.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('REMIND ME', style: OvType.label(c.textPrimary, size: 13)),
                const SizedBox(height: OvSpace.sm),
                Text(
                  'Reminders arrive around 9:00 before renewals and trial '
                  'endings. Android may deliver them a little later to save '
                  'battery.',
                  style: TextStyle(color: c.textSecondary, fontSize: 13.5),
                ),
                const SizedBox(height: OvSpace.lg),
                LeadDaysSelector(
                  value: value,
                  onChanged: (v) => setState(() => value = v),
                ),
                const SizedBox(height: OvSpace.xl),
                OvPrimaryButton(
                  key: const Key('lead-save'),
                  label: 'Save',
                  onPressed: () => Navigator.of(ctx).pop(value),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Single-choice sheet helper.
Future<T?> pickOption<T>(
  BuildContext context, {
  required String title,
  required List<T> options,
  required T current,
  required String Function(T) labelOf,
  String Function(T)? subtitleOf,
}) {
  final c = OvColors.of(context);
  return showModalBottomSheet<T>(
    context: context,
    // Scroll-controlled + scrollable: long option lists and large text
    // never overflow the sheet.
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpace.gutter,
                0,
                OvSpace.gutter,
                OvSpace.sm,
              ),
              child: Text(
                title.toUpperCase(),
                style: OvType.label(c.textPrimary, size: 13),
              ),
            ),
            for (final o in options)
              ListTile(
                minTileHeight: 56,
                title: Text(labelOf(o)),
                subtitle: subtitleOf == null
                    ? null
                    : Text(
                        subtitleOf(o),
                        style: TextStyle(color: c.textSecondary),
                      ),
                trailing: o == current
                    ? Icon(
                        Icons.check,
                        color: c.textPrimary,
                        semanticLabel: 'Selected',
                      )
                    : null,
                onTap: () => Navigator.of(ctx).pop(o),
              ),
            const SizedBox(height: OvSpace.md),
          ],
        ),
      ),
    ),
  );
}
