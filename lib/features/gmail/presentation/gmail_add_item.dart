import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../dashboard/presentation/add_action_sheet.dart';
import '../application/gmail_controller.dart';
import 'gmail_routes.dart';

/// "Import from Gmail" appears in the Add sheet only when connected.
List<AddSheetItem> gmailAddItems(BuildContext context, WidgetRef ref) {
  final state = ref.watch(gmailControllerProvider);
  if (!state.isConnected) return const [];
  return [
    AddSheetItem(
      key: const Key('add-gmail'),
      icon: Icons.mark_email_unread_outlined,
      title: 'Import from Gmail',
      subtitle: state.pending.isEmpty
          ? 'Scan receipts (read-only)'
          : '${state.pending.length} to review',
      onSelected: (c) => c.push(
        state.pending.isEmpty ? GmailRoutes.connect : GmailRoutes.review,
      ),
    ),
  ];
}

/// Settings row for the Gmail connection.
Widget gmailSettingsRow(BuildContext context, WidgetRef ref) {
  final state = ref.watch(gmailControllerProvider);
  return OvRow(
    key: const Key('settings-gmail'),
    icon: Icons.alternate_email,
    title: 'Gmail connection',
    subtitle: switch (state.connection) {
      GmailConnection.disconnected => 'Off · optional, read-only',
      GmailConnection.connected => state.email ?? 'Connected',
      GmailConnection.needsReconnect => 'Reconnect needed',
    },
    onTap: () => context.push(GmailRoutes.connect),
  );
}

/// Home card shown while detected subscriptions await review.
List<Widget> gmailHomeCards(BuildContext context, WidgetRef ref) {
  final state = ref.watch(gmailControllerProvider);
  final c = OvColors.of(context);
  if (state.pending.isEmpty) return const [];
  return [
    Padding(
      padding: const EdgeInsets.fromLTRB(
        OvSpace.gutter,
        OvSpace.md,
        OvSpace.gutter,
        0,
      ),
      child: OvCard(
        key: const Key('home-gmail-review'),
        onTap: () => context.push(GmailRoutes.review),
        child: Row(
          children: [
            Icon(Icons.mark_email_unread_outlined, color: c.accent),
            const SizedBox(width: OvSpace.md),
            Expanded(
              child: Text(
                '${state.pending.length} possible subscriptions found in Gmail. Review them.',
                style: TextStyle(color: c.textPrimary, fontSize: 14),
              ),
            ),
            Icon(Icons.chevron_right, color: c.textSecondary),
          ],
        ),
      ),
    ),
  ];
}
