import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/currencies.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/errors/setup_issue.dart';
import '../../../core/widgets/setup_help_panel.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../authentication/application/auth_providers.dart';
import '../application/theme_controller.dart' show profileActionsProvider;
import 'appearance_screen.dart';
import 'preference_pickers.dart';

/// First-run setup: currency, reminder lead time and theme.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  String _currency = Currencies.defaultCode;
  int _lead = 3;
  bool _busy = false;

  /// Choices the user actually changed on this screen. Only these are
  /// written, so finishing onboarding never overwrites stored preferences
  /// with screen defaults (even if the profile changed concurrently).
  bool _currencyEdited = false;

  /// 0 = appearance, 1 = currency and reminders.
  int _step = 0;
  bool _leadEdited = false;

  /// Set when the server rejected finishing (shown persistently).
  AppException? _rejected;

  /// True when the choice was saved on the phone but not yet confirmed by
  /// the server (offline). Home opens once it is confirmed.
  bool _waitingForSync = false;

  Future<void> _finish() async {
    setState(() {
      _busy = true;
      _rejected = null;
      _waitingForSync = false;
    });
    try {
      final synced = await ref.read(profileActionsProvider).update({
        if (_currencyEdited) 'currencyPreference': _currency,
        if (_leadEdited) 'reminderLeadDays': _lead,
        'onboardingCompleted': true,
      });
      // Routing to Home follows the server-confirmed profile.
      if (!synced && mounted) setState(() => _waitingForSync = true);
    } on AppException catch (e) {
      if (!mounted) return;
      if (e.code == AppErrorCode.permissionDenied) {
        setState(() => _rejected = e);
      } else {
        showOvSnack(context, e.message, error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    final stored = ref.watch(profileProvider).value;
    if (stored != null) {
      if (!_currencyEdited) _currency = stored.currencyPreference;
      if (!_leadEdited) _lead = stored.reminderLeadDays;
    }
    final name = stored?.displayName ?? '';
    return PopScope(
      // Back on step 2 returns to step 1 instead of leaving onboarding.
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step == 1) setState(() => _step = 0);
      },
      child: Scaffold(
        body: SafeArea(
          child: _step == 0
              ? AppearanceStep(onContinue: () => setState(() => _step = 1))
              : ListView(
                  padding: const EdgeInsets.all(OvSpace.gutter),
                  children: [
                    const FittedWordmark(size: 28),
                    const SizedBox(height: OvSpace.xxl),
                    Text(
                      name.isEmpty
                          ? 'SET UP'
                          : 'HELLO,\n${name.split(' ').first.toUpperCase()}',
                      style: OvType.wordmark(
                        c.textPrimary,
                        size: 30,
                      ).copyWith(height: 1.15),
                    ),
                    const SizedBox(height: OvSpace.md),
                    Text(
                      'Two quick choices. You can change them any time in Settings.',
                      style: t.bodyMedium?.copyWith(color: c.textSecondary),
                    ),
                    const OvSectionLabel(
                      '02  Main currency',
                      padding: EdgeInsets.only(
                        top: OvSpace.xxl,
                        bottom: OvSpace.sm,
                      ),
                    ),
                    OvGroup(
                      children: [
                        OvRow(
                          icon: Icons.payments_outlined,
                          title: Currencies.of(_currency).name,
                          subtitle: '$_currency · used for new subscriptions',
                          onTap: () async {
                            final v = await pickCurrency(context, _currency);
                            if (v != null) {
                              setState(() {
                                _currencyEdited = true;
                                _currency = v;
                              });
                            }
                          },
                        ),
                      ],
                    ),
                    const OvSectionLabel(
                      '03  Remind me',
                      padding: EdgeInsets.only(
                        top: OvSpace.xl,
                        bottom: OvSpace.sm,
                      ),
                    ),
                    LeadDaysSelector(
                      value: _lead,
                      onChanged: (v) => setState(() {
                        _leadEdited = true;
                        _lead = v;
                      }),
                    ),
                    if (_rejected != null) ...[
                      const SizedBox(height: OvSpace.xl),
                      SetupHelpPanel(
                        issue: SetupIssue.firestoreRulesDenied,
                        detail: SetupIssue.detailOf(_rejected),
                      ),
                    ],
                    if (_waitingForSync) ...[
                      const SizedBox(height: OvSpace.xl),
                      Text(
                        'Saved on this phone. OneVault opens your dashboard as soon '
                        'as it is back online.',
                        key: const Key('onboarding-waiting'),
                        style: t.bodyMedium?.copyWith(color: c.textSecondary),
                      ),
                    ],
                    const SizedBox(height: OvSpace.xxxl),
                    OvPrimaryButton(
                      key: const Key('onboarding-finish'),
                      label: 'Get started',
                      loading: _busy,
                      onPressed: _finish,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
