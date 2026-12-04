import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_controls.dart';
import '../application/auth_actions.dart';
import 'auth_scaffold.dart';

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Guard against double submission (keyboard "done" + button tap).
    if (_busy) return;
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await ref.read(authActionsProvider).sendPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
    } on AppException catch (e) {
      if (mounted) showOvSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return AuthScaffold(
      headline: 'Reset password',
      description:
          'Enter your account email. If an account exists, we will send a '
          'secure link to choose a new password.',
      children: [
        Form(
          key: _form,
          child: TextFormField(
            key: const Key('reset-email'),
            controller: _email,
            enabled: !_sent,
            decoration: const InputDecoration(labelText: 'Email'),
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            onFieldSubmitted: (_) => _submit(),
            validator: AuthValidators.email,
          ),
        ),
        const SizedBox(height: OvSpace.xl),
        if (_sent)
          Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(OvSpace.lg),
              decoration: BoxDecoration(
                border: Border.all(color: c.border),
                borderRadius: OvRadius.mdAll,
              ),
              child: Row(
                children: [
                  Icon(Icons.mark_email_read_outlined, color: c.textPrimary),
                  const SizedBox(width: OvSpace.md),
                  Expanded(
                    child: Text(
                      'Check your inbox for the reset link, then sign in with '
                      'your new password.',
                      style: TextStyle(color: c.textPrimary, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          OvPrimaryButton(
            key: const Key('reset-submit'),
            label: 'Send reset link',
            loading: _busy,
            onPressed: _submit,
          ),
        if (_sent) ...[
          const SizedBox(height: OvSpace.lg),
          OvSecondaryButton(
            label: 'Back to sign in',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ],
    );
  }
}
