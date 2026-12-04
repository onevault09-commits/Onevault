import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/errors/setup_issue.dart';
import '../../../core/widgets/setup_help_panel.dart';
import '../application/theme_controller.dart';
import '../domain/user_profile.dart';
import 'preference_pickers.dart';

/// Onboarding step 1: appearance. Shown after sign-in, before the rest of
/// setup. Each choice applies immediately and is saved to the account; if
/// the server rejects the change the theme is rolled back and the reason
/// is shown here.
class AppearanceStep extends ConsumerStatefulWidget {
  const AppearanceStep({super.key, required this.onContinue});

  final VoidCallback onContinue;

  @override
  ConsumerState<AppearanceStep> createState() => _AppearanceStepState();
}

class _AppearanceStepState extends ConsumerState<AppearanceStep> {
  static const _descriptions = {
    ThemePreference.dark: 'Black, white and grey (Nothing style)',
    ThemePreference.light: 'Light grey and white',
    ThemePreference.system: 'Follows your phone’s dark-mode setting',
  };

  AppException? _error;

  Future<void> _choose(ThemePreference option) async {
    setState(() => _error = null);
    try {
      await ref.read(themeControllerProvider.notifier).set(option);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    final selected = ref.watch(themeControllerProvider);
    return ListView(
      padding: const EdgeInsets.all(OvSpace.gutter),
      children: [
        const FittedWordmark(size: 28),
        const SizedBox(height: OvSpace.xxl),
        Text('01  APPEARANCE', style: OvType.label(c.textSecondary, size: 12)),
        const SizedBox(height: OvSpace.sm),
        Text(
          'Choose how OneVault looks. You can change it any time in '
          'Settings.',
          style: t.bodyMedium?.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: OvSpace.xl),
        for (final option in ThemePreference.values)
          Padding(
            padding: const EdgeInsets.only(bottom: OvSpace.sm),
            child: _Option(
              key: Key('appearance-${option.name}'),
              title: themeLabel(option),
              description: _descriptions[option]!,
              selected: option == selected,
              onTap: () => _choose(option),
            ),
          ),
        if (_error != null) ...[
          const SizedBox(height: OvSpace.md),
          if (_error!.code == AppErrorCode.permissionDenied)
            SetupHelpPanel(
              issue: SetupIssue.firestoreRulesDenied,
              detail: SetupIssue.detailOf(_error),
            )
          else
            Text(
              _error!.message,
              style: TextStyle(color: c.accentText, fontSize: 14),
            ),
        ],
        const SizedBox(height: OvSpace.xl),
        OvPrimaryButton(
          key: const Key('appearance-continue'),
          label: 'Continue',
          onPressed: widget.onContinue,
        ),
      ],
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: OvRadius.mdAll,
          side: BorderSide(color: selected ? c.textPrimary : c.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(OvSpace.lg),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        description,
                        style: OvType.mono(c.textSecondary, size: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: OvSpace.md),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? c.textPrimary : c.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
