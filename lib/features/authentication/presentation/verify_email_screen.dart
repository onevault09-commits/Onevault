import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_controls.dart';
import '../application/auth_actions.dart';
import '../application/auth_providers.dart';
import 'auth_scaffold.dart';
import 'sign_out_flow.dart';

/// Blocks unverified email/password accounts until the Firebase
/// verification link has been used. Refreshes on resume and periodically.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  late final AppLifecycleListener _lifecycle;
  Timer? _poll;
  bool _checking = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => _check(silent: true));
    _poll = Timer.periodic(
      const Duration(seconds: 8),
      (_) => _check(silent: true),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking) return;
    if (mounted) setState(() => _checking = true);
    try {
      final ok = await ref.read(authActionsProvider).refreshVerification();
      if (!ok && !silent && mounted) {
        showOvSnack(
          context,
          'Not verified yet. Open the link in the email, then try again.',
        );
      }
    } on AppException catch (e) {
      if (!silent && mounted) showOvSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _sending = true);
    try {
      await ref.read(authActionsProvider).resendVerification();
      if (mounted) showOvSnack(context, 'Verification email sent.');
    } on AppException catch (e) {
      if (mounted) showOvSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final email = ref.watch(authUserProvider).value?.email ?? 'your email';
    final cooldown = ref.watch(resendCooldownProvider);
    return PopScope(
      canPop: false,
      child: AuthScaffold(
        headline: 'Verify email',
        description:
            'We sent a verification link to $email. Open it on this phone '
            'or any device, then return here. This screen refreshes '
            'automatically.',
        step: '03',
        children: [
          Container(
            padding: const EdgeInsets.all(OvSpace.lg),
            decoration: BoxDecoration(
              border: Border.all(color: c.border),
              borderRadius: OvRadius.mdAll,
            ),
            child: Row(
              children: [
                Icon(Icons.mark_email_unread_outlined, color: c.textPrimary),
                const SizedBox(width: OvSpace.md),
                Expanded(
                  child: Text(
                    "Can't find it? Check spam or promotions folders.",
                    style: TextStyle(color: c.textSecondary, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: OvSpace.xxl),
          OvPrimaryButton(
            key: const Key('verify-check'),
            label: "I've verified my email",
            loading: _checking,
            onPressed: _check,
          ),
          const SizedBox(height: OvSpace.md),
          OvSecondaryButton(
            key: const Key('verify-resend'),
            label: cooldown > 0
                ? 'Resend email in ${cooldown}s'
                : (_sending ? 'Sending…' : 'Resend verification email'),
            onPressed: cooldown > 0 || _sending ? null : _resend,
          ),
          const SizedBox(height: OvSpace.lg),
          Center(
            child: TextButton(
              onPressed: () => signOutWithConfirmation(context, ref),
              child: const Text('Use a different account'),
            ),
          ),
        ],
      ),
    );
  }
}
