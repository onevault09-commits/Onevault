import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/ov_surfaces.dart';
import '../../subscriptions/presentation/sub_routes.dart';
import '../domain/user_profile.dart';
import 'settings_extra_rows.dart';

/// Rows contributed to Settings by other features.
class SettingsExtras {
  const SettingsExtras({
    this.preferences = const [],
    this.management = const [],
    this.integrations = const [],
    this.data = const [],
  });

  final List<Widget> preferences;
  final List<Widget> management;
  final List<Widget> integrations;
  final List<Widget> data;
}

SettingsExtras buildSettingsExtras(
  BuildContext context,
  WidgetRef ref,
  UserProfile profile,
) => SettingsExtras(
  preferences: [
    OvRow(
      key: const Key('settings-notifications'),
      icon: Icons.notifications_outlined,
      title: 'Notifications',
      subtitle: profile.notificationsEnabled
          ? 'Payment reminders, renewals'
          : 'Off',
      onTap: () => context.push(SubRoutes.notifications),
    ),
  ],
  management: [
    OvRow(
      icon: Icons.sell_outlined,
      title: 'Categories',
      subtitle: 'Browse by category',
      onTap: () => context.push(SubRoutes.categories),
    ),
    OvRow(
      key: const Key('settings-archived'),
      icon: Icons.archive_outlined,
      title: 'Archived subscriptions',
      subtitle: 'View archived and cancelled records',
      onTap: () => context.push(SubRoutes.archived),
    ),
  ],
  integrations: integrationRows(context, ref, profile),
  data: dataRows(context, ref, profile),
);
