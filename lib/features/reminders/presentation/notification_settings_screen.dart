import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../authentication/application/auth_providers.dart';
import '../../settings/application/theme_controller.dart';
import '../../settings/presentation/preference_pickers.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../application/reminder_sync.dart';

class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final profile = ref.watch(profileProvider).value;
    final permission = ref.watch(notificationPermissionProvider);
    ref.watch(subscriptionsProvider);
    final plan = ref.read(reminderSyncProvider).currentPlan();
    final health = ref.watch(reminderHealthProvider);
    if (profile == null) {
      return const OvSubpageScaffold(
        title: 'Notifications',
        body: OvLoadingView(),
      );
    }

    Future<void> update(Map<String, Object?> prefs) async {
      try {
        await ref.read(profileActionsProvider).update(prefs);
      } on AppException catch (e) {
        if (context.mounted) showOvSnack(context, e.message, error: true);
      }
    }

    return OvSubpageScaffold(
      title: 'Notifications',
      body: ListView(
        padding: const EdgeInsets.all(OvSpace.gutter),
        children: [
          OvGroup(
            children: [
              OvRow(
                icon: Icons.notifications_outlined,
                title: 'Renewal & trial reminders',
                subtitle: profile.notificationsEnabled ? 'On' : 'Off',
                trailing: Switch(
                  key: const Key('notifications-toggle'),
                  value: profile.notificationsEnabled,
                  onChanged: (v) => update({'notificationsEnabled': v}),
                ),
              ),
              OvRow(
                key: const Key('notifications-lead'),
                icon: Icons.event_outlined,
                title: 'Remind me',
                subtitle:
                    '${leadLabel(profile.reminderLeadDays)} · around 09:00',
                onTap: () async {
                  final v = await pickLeadDays(
                    context,
                    profile.reminderLeadDays,
                  );
                  if (v != null && v != profile.reminderLeadDays) {
                    await update({'reminderLeadDays': v});
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: OvSpace.lg),
          if (health != null) ...[
            OvCard(
              key: const Key('reminder-health'),
              highlighted: true,
              child: Text(
                health,
                style: TextStyle(color: c.textPrimary, fontSize: 14),
              ),
            ),
            const SizedBox(height: OvSpace.lg),
          ],
          permission.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (granted) => granted
                ? const SizedBox.shrink()
                : OvCard(
                    highlighted: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Notifications are blocked for OneVault on this phone, so '
                          'reminders cannot appear.',
                          style: TextStyle(color: c.textPrimary, fontSize: 14),
                        ),
                        const SizedBox(height: OvSpace.md),
                        OvPrimaryButton(
                          label: 'Allow notifications',
                          onPressed: () async {
                            final ok = await ref
                                .read(reminderSyncProvider)
                                .requestPermission();
                            if (!ok && context.mounted) {
                              showOvSnack(
                                context,
                                'Permission denied. Enable it in Android Settings › Apps › OneVault › Notifications.',
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
          ),
          Text(
            'Reminders are scheduled on this phone for the next 60 days and are '
            'restored after a restart. Android may deliver them a few minutes '
            'late to save battery.',
            style: TextStyle(color: c.textSecondary, fontSize: 13.5),
          ),
          OvSectionLabel(
            'Scheduled (${plan.length})',
            padding: const EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
          ),
          if (plan.isEmpty)
            Text(
              'No upcoming reminders.',
              style: TextStyle(color: c.textSecondary),
            )
          else
            for (final r in plan.take(20))
              Padding(
                padding: const EdgeInsets.only(bottom: OvSpace.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Minimum width keeps dates aligned; grows with text size.
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 72),
                      child: Text(
                        r.date.displayShort(),
                        style: OvType.mono(c.textSecondary, size: 12.5),
                      ),
                    ),
                    const SizedBox(width: OvSpace.sm),
                    Expanded(
                      child: Text(
                        r.title,
                        style: TextStyle(color: c.textPrimary, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
