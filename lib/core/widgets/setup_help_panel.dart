import 'package:material_ui/material_ui.dart';

import '../errors/setup_issue.dart';
import '../theme/ov_theme.dart';
import '../theme/tokens.dart';

/// Persistent, step-by-step explanation of a configuration problem that the
/// project owner must fix. It stays on screen until the user acts (it is
/// never a transient snackbar) and states exactly what is missing.
class SetupHelpPanel extends StatelessWidget {
  const SetupHelpPanel({
    super.key,
    required this.issue,
    this.detail,
    this.actions = const [],
  });

  final SetupIssue issue;

  /// Technical code for diagnosis, e.g. `firebase_auth/operation-not-allowed`.
  final String? detail;

  /// Buttons shown under the steps (e.g. Try again, Sign out).
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        key: Key('setup-${issue.name}'),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: OvRadius.mdAll,
          border: Border.all(color: c.accent),
        ),
        child: Padding(
          padding: const EdgeInsets.all(OvSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'SETUP REQUIRED',
                style: OvType.label(c.accentText, size: 11),
              ),
              const SizedBox(height: OvSpace.sm),
              Text(issue.title, style: t.titleSmall),
              const SizedBox(height: OvSpace.sm),
              Text(
                issue.explanation,
                style: t.bodyMedium?.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: OvSpace.md),
              for (var i = 0; i < issue.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: OvSpace.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i + 1}.',
                        style: OvType.mono(c.textPrimary, size: 13),
                      ),
                      const SizedBox(width: OvSpace.sm),
                      Expanded(
                        child: SelectableText(
                          issue.steps[i],
                          style: t.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              if (detail != null) ...[
                const SizedBox(height: OvSpace.xs),
                SelectableText(
                  'Details: $detail',
                  style: OvType.mono(c.textSecondary, size: 12),
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: OvSpace.md),
                for (final a in actions)
                  Padding(
                    padding: const EdgeInsets.only(top: OvSpace.sm),
                    child: a,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
