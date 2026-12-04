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

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  /// Set when Firebase reports the provider is disabled (owner must fix).
  AppException? _setup;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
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
          .signInWithEmail(_email.text, _password.text);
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
      headline: 'Welcome back',
      description: 'Sign in with your email and password.',
      step: '02',
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('login-email'),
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
                  key: const Key('login-password'),
                  controller: _password,
                  label: 'Password',
                  autofillHints: const [AutofillHints.password],
                  validator: AuthValidators.loginPassword,
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: () =>
                context.push(Routes.resetPassword, extra: _email.text),
            child: const Text('Forgot password?'),
          ),
        ),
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
            child: Row(
              children: [
                Icon(Icons.error_outline, size: 18, color: c.accent),
                const SizedBox(width: OvSpace.sm),
                Expanded(
                  child: Text(
                    _error!,
                    style: TextStyle(color: c.accentText, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: OvSpace.md),
        ],
        OvPrimaryButton(
          key: const Key('login-submit'),
          label: 'Sign in',
          loading: _busy,
          onPressed: _submit,
        ),
        const SizedBox(height: OvSpace.xl),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'New to OneVault?',
              style: TextStyle(color: c.textSecondary, fontSize: 14),
            ),
            TextButton(
              onPressed: () => context.pushReplacement(Routes.register),
              child: const Text('Create account'),
            ),
          ],
        ),
      ],
    );
  }
}
