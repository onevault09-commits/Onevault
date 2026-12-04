import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/setup_issue.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/setup_help_panel.dart';
import '../application/auth_providers.dart';
import 'sign_out_flow.dart';

/// Shown while the session or profile is being restored, and when profile
/// setup failed (with retry).
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final status = ref.watch(sessionStatusProvider);
    final failed = status == SessionStatus.profileError;
    final error = failed
        ? (ref.watch(profileBootstrapProvider).error ??
              ref.watch(profileProvider).error)
        : null;
    final issue = error == null ? null : SetupIssue.forProfileFailure(error);
    void retry() {
      ref.invalidate(profileBootstrapProvider);
      ref.invalidate(profileProvider);
    }

    final actions = [
      OvPrimaryButton(label: 'Try again', onPressed: retry),
      OvSecondaryButton(
        label: 'Sign out',
        onPressed: () => signOutWithConfirmation(context, ref),
      ),
    ];
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          // Scrolls so a long setup explanation never overflows (small
          // screens, large text).
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(OvSpace.gutter),
            child: ConstrainedBox(
              // Full width as well as full height: without the width the
              // column shrinks to its content and sits at the left edge.
              constraints: BoxConstraints(
                minWidth: constraints.maxWidth - OvSpace.gutter * 2,
                minHeight: constraints.maxHeight - OvSpace.gutter * 2,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const OvWordmark(size: 40),
                  const SizedBox(height: OvSpace.md),
                  Text(
                    'SUBSCRIPTIONS UNDER CONTROL',
                    style: OvType.label(c.textSecondary, size: 11),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: OvSpace.huge),
                  if (!failed)
                    const OvDotsLoader()
                  else if (issue != null)
                    SetupHelpPanel(
                      issue: issue,
                      detail: SetupIssue.detailOf(error),
                      actions: actions,
                    )
                  else ...[
                    Text(
                      'We could not load your account. Check your connection '
                      'and try again.',
                      key: const Key('profile-error-network'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.textSecondary, fontSize: 14),
                    ),
                    const SizedBox(height: OvSpace.xl),
                    actions[0],
                    const SizedBox(height: OvSpace.md),
                    actions[1],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
