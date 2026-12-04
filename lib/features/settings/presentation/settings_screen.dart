import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/currencies.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/routing/routes.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../authentication/application/auth_providers.dart';
import '../application/theme_controller.dart';
import '../domain/user_profile.dart';
import 'preference_pickers.dart';
import 'settings_sections.dart';
import '../../authentication/presentation/sign_out_flow.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _update(
    BuildContext context,
    WidgetRef ref,
    Map<String, Object?> prefs,
  ) async {
    try {
      final synced = await ref.read(profileActionsProvider).update(prefs);
      if (!synced && context.mounted) {
        showOvSnack(context, 'Saved offline. It will sync when you reconnect.');
      }
    } on AppException catch (e) {
      if (context.mounted) showOvSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final theme = ref.watch(themeControllerProvider);
    if (profile == null) return const Scaffold(body: OvLoadingView());
    final cur = Currencies.of(profile.currencyPreference);
    final extra = buildSettingsExtras(context, ref, profile);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: OvSpace.xxxl),
          children: [
            OvPageHeader(
              subtitle: 'Settings',
              actions: [
                Semantics(
                  label: 'OneVault',
                  child: const Padding(
                    padding: EdgeInsets.only(
                      top: OvSpace.sm,
                      right: OvSpace.sm,
                    ),
                    child: OvRingsMark(size: 36),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: OvSpace.gutter),
              child: _AccountCard(profile: profile),
            ),
            _Section('App preferences', [
              OvRow(
                icon: Icons.contrast,
                title: 'Theme',
                subtitle:
                    themeLabel(theme) +
                    (theme == ThemePreference.dark ? ' (Nothing style)' : ''),
                onTap: () async {
                  final v = await pickOption<ThemePreference>(
                    context,
                    title: 'Theme',
                    options: ThemePreference.values,
                    current: theme,
                    labelOf: themeLabel,
                  );
                  if (v == null) return;
                  try {
                    await ref.read(themeControllerProvider.notifier).set(v);
                  } on AppException catch (e) {
                    // The theme was rolled back; say why.
                    if (context.mounted) {
                      showOvSnack(context, e.message, error: true);
                    }
                  }
                },
              ),
              ...extra.preferences,
              OvRow(
                icon: Icons.payments_outlined,
                title: 'Currency',
                subtitle: '${cur.name} (${cur.symbol})',
                onTap: () async {
                  final v = await pickCurrency(
                    context,
                    profile.currencyPreference,
                  );
                  if (v != null && context.mounted) {
                    await _update(context, ref, {'currencyPreference': v});
                  }
                },
              ),
              OvRow(
                icon: Icons.language,
                title: 'Language',
                subtitle: 'English',
                onTap: () => showOvSnack(
                  context,
                  'English is currently the only available language.',
                ),
              ),
            ]),
            _Section('Subscription management', [
              OvRow(
                icon: Icons.view_agenda_outlined,
                title: 'Default view',
                subtitle: profile.defaultView == DefaultView.list
                    ? 'List'
                    : 'Compact',
                onTap: () async {
                  final v = await pickOption<DefaultView>(
                    context,
                    title: 'Default view',
                    options: DefaultView.values,
                    current: profile.defaultView,
                    labelOf: (v) => v == DefaultView.list ? 'List' : 'Compact',
                    subtitleOf: (v) => v == DefaultView.list
                        ? 'Service, plan, amount and renewal'
                        : 'Denser rows, more subscriptions per screen',
                  );
                  if (v != null && context.mounted) {
                    await _update(context, ref, {'defaultView': v.name});
                  }
                },
              ),
              OvRow(
                icon: Icons.event_outlined,
                title: 'Reminder settings',
                subtitle: '${leadLabel(profile.reminderLeadDays)} renewal',
                onTap: () => _editLead(context, ref, profile.reminderLeadDays),
              ),
              ...extra.management,
            ]),
            if (extra.integrations.isNotEmpty)
              _Section('Connections & AI', extra.integrations),
            _Section('Data & privacy', [
              ...extra.data,
              OvRow(
                icon: Icons.policy_outlined,
                title: 'Terms & privacy',
                subtitle: 'How OneVault uses your data',
                onTap: () => context.push(Routes.privacy),
              ),
            ]),
            _Section('About', [
              const OvRow(
                icon: Icons.info_outline,
                title: 'App version',
                subtitle: 'v${AppConfig.appVersion}',
              ),
              OvRow(
                key: const Key('settings-sign-out'),
                icon: Icons.logout,
                title: 'Sign out',
                onTap: () async {
                  final ok = await confirmOv(
                    context,
                    title: 'Sign out?',
                    message:
                        'Scheduled reminders on this phone will stop until '
                        'you sign in again.',
                    confirmLabel: 'Sign out',
                  );
                  if (ok && context.mounted) {
                    await signOutWithConfirmation(context, ref);
                  }
                },
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Future<void> _editLead(
    BuildContext context,
    WidgetRef ref,
    int current,
  ) async {
    final v = await pickLeadDays(context, current);
    if (v != null && v != current && context.mounted) {
      await _update(context, ref, {'reminderLeadDays': v});
    }
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.rows);
  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OvSectionLabel(title),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: OvSpace.gutter),
          child: OvGroup(children: rows),
        ),
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.profile});
  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    return OvCard(
      semanticLabel: 'Account ${profile.displayName} ${profile.email}',
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: c.textSecondary),
              color: c.background,
            ),
            child: Text(
              profile.initials,
              style: OvType.wordmark(c.textPrimary, size: 22),
            ),
          ),
          const SizedBox(width: OvSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.displayName.isEmpty
                      ? 'OneVault user'
                      : profile.displayName,
                  style: t.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  profile.email,
                  style: OvType.mono(c.textSecondary, size: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
