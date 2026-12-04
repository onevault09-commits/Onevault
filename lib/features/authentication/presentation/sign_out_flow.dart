import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/widgets/ov_controls.dart';
import '../application/auth_actions.dart';

/// Signs out. If some changes have not synced yet, the user chooses between
/// staying signed in and discarding them; nothing is discarded silently.
/// Returns true when the user was signed out.
Future<bool> signOutWithConfirmation(
  BuildContext context,
  WidgetRef ref,
) async {
  final actions = ref.read(authActionsProvider);
  try {
    await actions.signOut();
    return true;
  } on AppException catch (e) {
    if (e.code != AppErrorCode.unsyncedChanges) {
      if (context.mounted) showOvSnack(context, e.message, error: true);
      return false;
    }
  }
  if (!context.mounted) return false;
  final c = OvColors.of(context);
  final discard = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Changes not synced yet'),
      content: const Text(
        'Some changes you made on this phone have not reached your account '
        'yet, probably because you are offline. If you sign out now they will '
        'be discarded. Stay signed in and reconnect to keep them.',
      ),
      actions: [
        TextButton(
          key: const Key('signout-stay'),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Stay signed in'),
        ),
        TextButton(
          key: const Key('signout-discard'),
          onPressed: () => Navigator.of(ctx).pop(true),
          style: TextButton.styleFrom(foregroundColor: c.accentText),
          child: const Text('Sign out and discard'),
        ),
      ],
    ),
  );
  if (discard != true) return false;
  try {
    await actions.signOut(discardUnsynced: true);
    return true;
  } on AppException catch (e) {
    if (context.mounted) showOvSnack(context, e.message, error: true);
    return false;
  }
}
