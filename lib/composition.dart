import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'features/authentication/application/auth_actions.dart';
import 'features/gmail/application/gmail_controller.dart';

/// Cross-feature wiring applied to every app [ProviderScope].
///
/// Sign-out hooks run *before* Firebase and Google sign-out, so features can
/// still use the session (e.g. Gmail obtains a token silently to revoke
/// its grant at Google).
List<Override> compositionOverrides() => [
  signOutHooksProvider.overrideWith(
    (ref) => [
      () async {
        await ref.read(gmailControllerProvider.notifier).revokeForSignOut();
      },
    ],
  ),
];
