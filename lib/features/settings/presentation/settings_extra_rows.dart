import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../assistant/presentation/assistant_settings_row.dart';
import '../../gmail/presentation/gmail_add_item.dart';
import '../application/export_actions.dart';
import '../domain/user_profile.dart';

abstract final class SettingsRoutes {
  static const deleteAccount = '/settings/delete-account';
}

/// Gmail and AI rows.
List<Widget> integrationRows(
  BuildContext context,
  WidgetRef ref,
  UserProfile p,
) => [gmailSettingsRow(context, ref), aiSettingsRow(context, ref, p)];

/// Export and account deletion rows.
List<Widget> dataRows(BuildContext context, WidgetRef ref, UserProfile p) => [
  OvRow(
    key: const Key('settings-export'),
    icon: Icons.ios_share,
    title: 'Export data',
    subtitle: 'Download your data (CSV)',
    onTap: () async {
      try {
        await ref.read(exportActionsProvider).exportCsv();
      } on AppException catch (e) {
        if (context.mounted) showOvSnack(context, e.message, error: true);
      }
    },
  ),
  OvRow(
    key: const Key('settings-delete-account'),
    icon: Icons.delete_forever_outlined,
    title: 'Delete account',
    subtitle: 'Permanently remove your data',
    destructive: true,
    onTap: () => context.push(SettingsRoutes.deleteAccount),
  ),
];
