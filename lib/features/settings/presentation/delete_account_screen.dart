import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../authentication/application/auth_providers.dart';
import '../../authentication/data/auth_repository.dart';
import '../../authentication/presentation/password_field.dart';
import '../application/account_deletion.dart';

class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  static const removed = [
    'All subscriptions and their history',
    'Receipt records, and receipt files on this phone',
    'Your profile and preferences',
    'Gmail access (revoked at Google where possible)',
    'Scheduled reminders on this phone',
    'Your OneVault login',
  ];

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  DeletionStep? _step;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _usesPassword {
    final user = ref.read(authUserProvider).value;
    return user != null && AuthRepository.usesPassword(user);
  }

  Future<void> _delete() async {
    if (_step != null) return;
    if (_confirm.text.trim().toUpperCase() != 'DELETE') {
      setState(() => _error = 'Type DELETE to confirm.');
      return;
    }
    if (_usesPassword && _password.text.isEmpty) {
      setState(() => _error = 'Enter your password to confirm it’s you.');
      return;
    }
    setState(() {
      _error = null;
      _step = DeletionStep.confirmingIdentity;
    });
    try {
      await ref
          .read(accountDeletionProvider)
          .run(
            password: _usesPassword ? _password.text : null,
            onStep: (s) {
              if (mounted) setState(() => _step = s);
            },
          );
      // The session has ended; the router shows the welcome screen.
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _step = null;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final busy = _step != null;
    return OvSubpageScaffold(
      title: 'Delete account',
      bottom: OvPrimaryButton(
        key: const Key('delete-account-confirm'),
        label: 'Permanently delete my account',
        loading: busy,
        onPressed: _delete,
      ),
      body: ListView(
        padding: const EdgeInsets.all(OvSpace.gutter),
        children: [
          Text(
            'DELETE ACCOUNT',
            style: OvType.wordmark(c.accentText, size: 24),
          ),
          const SizedBox(height: OvSpace.md),
          Text(
            'This cannot be undone. It does not cancel any subscription with its '
            'provider — cancel those first if you need to.',
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 14.5,
              height: 1.45,
            ),
          ),
          const OvSectionLabel(
            'What will be removed',
            padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
          ),
          for (final r in DeleteAccountScreen.removed)
            Padding(
              padding: const EdgeInsets.only(bottom: OvSpace.xs),
              child: Text(
                '— $r',
                style: TextStyle(color: c.textSecondary, fontSize: 14),
              ),
            ),
          const SizedBox(height: OvSpace.xl),
          if (_usesPassword) ...[
            PasswordField(
              key: const Key('delete-password'),
              controller: _password,
              label: 'Password',
              autofillHints: const [AutofillHints.password],
            ),
            const SizedBox(height: OvSpace.md),
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: OvSpace.md),
              child: Text(
                'You’ll be asked to choose your Google account again to confirm it’s you.',
                style: OvType.mono(c.textSecondary, size: 12.5),
              ),
            ),
          // The instruction is ordinary wrapping text (a field label is
          // single-line and would be cut off with large text).
          Text(
            'Type DELETE to confirm',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: OvSpace.sm),
          Semantics(
            label: 'Type DELETE to confirm',
            child: TextField(
              key: const Key('delete-type-confirm'),
              controller: _confirm,
              enabled: !busy,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(hintText: 'DELETE'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: OvSpace.md),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const Key('delete-error'),
                style: TextStyle(color: c.accentText, fontSize: 14),
              ),
            ),
          ],
          if (_step != null) ...[
            const SizedBox(height: OvSpace.lg),
            Semantics(
              liveRegion: true,
              child: Text(
                _step!.label,
                style: OvType.mono(c.textSecondary, size: 13),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
