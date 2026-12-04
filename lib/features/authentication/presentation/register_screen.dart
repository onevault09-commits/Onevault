import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/errors/setup_issue.dart';
import '../../../core/widgets/setup_help_panel.dart';
import '../../../core/routing/routes.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_controls.dart';
import '../application/auth_actions.dart';
import 'auth_scaffold.dart';
import 'password_field.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  /// Set when Firebase reports the provider is disabled (owner must fix).
  AppException? _setup;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Guard against double submission (keyboard "done" + button tap).
    if (_busy) return;
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
      _setup = null;
    });
    try {
      await ref
          .read(authActionsProvider)
          .register(
            name: _name.text,
            email: _email.text,
            password: _password.text,
          );
      // The router moves to the verification screen automatically.
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.code == AppErrorCode.notConfigured) {
          _setup = e;
        } else {
          _error = e.message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return AuthScaffold(
      headline: 'Create account',
      description:
          'We will email you a verification link before you can use OneVault.',
      step: '02',
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('register-name'),
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Name'),
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: AuthValidators.name,
                ),
                const SizedBox(height: OvSpace.md),
                TextFormField(
                  key: const Key('register-email'),
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Email'),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: AuthValidators.email,
                ),
                const SizedBox(height: OvSpace.md),
                PasswordField(
                  key: const Key('register-password'),
                  controller: _password,
                  label: 'Password',
                  helperText:
                      'At least 8 characters with a letter and a number.',
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  validator: AuthValidators.newPassword,
                ),
                const SizedBox(height: OvSpace.md),
                PasswordField(
                  key: const Key('register-confirm'),
                  controller: _confirm,
                  label: 'Confirm password',
                  validator: (v) =>
                      v != _password.text ? 'Passwords do not match.' : null,
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: OvSpace.lg),
        if (_setup != null) ...[
          SetupHelpPanel(
            issue: SetupIssue.emailPasswordDisabled,
            detail: SetupIssue.detailOf(_setup),
          ),
          const SizedBox(height: OvSpace.md),
        ],
        if (_error != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: TextStyle(color: c.accentText, fontSize: 14),
            ),
          ),
          const SizedBox(height: OvSpace.md),
        ],
        OvPrimaryButton(
          key: const Key('register-submit'),
          label: 'Create account',
          loading: _busy,
          onPressed: _submit,
        ),
        const SizedBox(height: OvSpace.lg),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Already have an account?',
              style: TextStyle(color: c.textSecondary, fontSize: 14),
            ),
            TextButton(
              onPressed: () => context.pushReplacement(Routes.login),
              child: const Text('Sign in'),
            ),
          ],
        ),
      ],
    );
  }
}
