import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/errors/setup_issue.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/logger.dart';
import '../../../../core/widgets/ov_controls.dart';
import '../../../../core/widgets/setup_help_panel.dart';

/// Why the ledger could not be loaded, told apart instead of always
/// blaming the connection.
enum LedgerFailure { permission, offline, unexpected }

LedgerFailure classifyLedgerError(Object error) =>
    switch (AppException.from(error).code) {
      AppErrorCode.permissionDenied => LedgerFailure.permission,
      AppErrorCode.network || AppErrorCode.unavailable => LedgerFailure.offline,
      _ => LedgerFailure.unexpected,
    };

/// Error state for the subscription ledger. [onRetry] re-runs the query.
class LedgerErrorView extends StatelessWidget {
  const LedgerErrorView({
    super.key,
    required this.error,
    required this.onRetry,
  });

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final kind = classifyLedgerError(error);
    // The code only (no document data or user details).
    AppLog.warn(
      'ledger',
      'load failed (${kind.name})',
      SetupIssue.detailOf(error),
    );
    return switch (kind) {
      LedgerFailure.permission => SingleChildScrollView(
        key: const Key('ledger-error-permission'),
        padding: const EdgeInsets.all(OvSpace.gutter),
        child: SetupHelpPanel(
          issue: SetupIssue.firestoreRulesDenied,
          detail: SetupIssue.detailOf(error),
          actions: [OvSecondaryButton(label: 'Retry', onPressed: onRetry)],
        ),
      ),
      LedgerFailure.offline => OvMessageView(
        key: const Key('ledger-error-offline'),
        icon: Icons.cloud_off_outlined,
        title: 'You’re offline',
        body:
            'This phone has no saved copy of your subscriptions yet. Connect '
            'to the internet and retry.',
        isError: true,
        actionLabel: 'Retry',
        onAction: onRetry,
      ),
      LedgerFailure.unexpected => OvMessageView(
        key: const Key('ledger-error-unexpected'),
        icon: Icons.error_outline,
        title: 'Could not load subscriptions',
        body:
            'Something unexpected went wrong (${SetupIssue.detailOf(error) ?? 'unknown error'}). '
            'Retry, and if it keeps happening, sign out and back in.',
        isError: true,
        actionLabel: 'Retry',
        onAction: onRetry,
      ),
    };
  }
}
