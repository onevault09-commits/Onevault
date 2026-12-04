import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../application/gmail_controller.dart';
import '../domain/gmail_models.dart';
import 'gmail_routes.dart';

/// Separate, explicit Gmail connection. Explains access before asking.
class GmailConnectScreen extends ConsumerWidget {
  const GmailConnectScreen({super.key});

  static const accessPoints = [
    'Read-only access (gmail.readonly). OneVault cannot send, delete, label or change email.',
    'Searches only the last $gmailSearchMonths months for receipts, renewals and free-trial emails.',
    'Emails are read on this phone. Only the service name, amount, currency, dates and billing cycle are extracted.',
    'Raw emails are never stored or uploaded. Nothing is imported until you review and confirm it.',
    'You can disconnect at any time; access is revoked at Google.',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    final state = ref.watch(gmailControllerProvider);
    final ctrl = ref.read(gmailControllerProvider.notifier);
    final fmt = DateFormat('dd MMM yyyy, HH:mm');

    return OvSubpageScaffold(
      title: 'Gmail',
      body: ListView(
        padding: const EdgeInsets.all(OvSpace.gutter),
        children: [
          Text(
            'CONNECT GMAIL',
            style: OvType.wordmark(c.textPrimary, size: 26),
          ),
          const SizedBox(height: OvSpace.md),
          Text(
            'Optional. Find subscriptions in your receipt emails. This is separate '
            'from signing in to OneVault.',
            style: t.bodyMedium?.copyWith(color: c.textSecondary),
          ),
          const OvSectionLabel(
            'What OneVault will access',
            padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
          ),
          for (final p in accessPoints)
            Padding(
              padding: const EdgeInsets.only(bottom: OvSpace.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7, right: OvSpace.md),
                    child: Container(width: 5, height: 5, color: c.textPrimary),
                  ),
                  Expanded(
                    child: Text(
                      p,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: OvSpace.lg),
          OvCard(
            highlighted: state.connection == GmailConnection.needsReconnect,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      state.isConnected
                          ? Icons.mark_email_read_outlined
                          : Icons.mail_outline,
                      color: state.connection == GmailConnection.needsReconnect
                          ? c.accent
                          : c.textPrimary,
                    ),
                    const SizedBox(width: OvSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            switch (state.connection) {
                              GmailConnection.disconnected => 'Not connected',
                              GmailConnection.connected => 'Connected',
                              GmailConnection.needsReconnect =>
                                'Reconnect needed',
                            },
                            key: const Key('gmail-status'),
                            style: t.titleMedium,
                          ),
                          if (state.email != null)
                            Text(
                              state.email!,
                              style: OvType.mono(c.textSecondary, size: 12.5),
                            ),
                          if (state.lastScan != null)
                            Text(
                              'Last scan ${fmt.format(state.lastScan!)}',
                              style: OvType.mono(c.textSecondary, size: 12),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (state.message != null) ...[
                  const SizedBox(height: OvSpace.md),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      state.message!,
                      key: const Key('gmail-message'),
                      style: TextStyle(color: c.textPrimary, fontSize: 14),
                    ),
                  ),
                ],
                const SizedBox(height: OvSpace.lg),
                if (state.connection == GmailConnection.disconnected)
                  OvPrimaryButton(
                    key: const Key('gmail-connect'),
                    label: 'Connect Gmail (read-only)',
                    onPressed: () async {
                      final ok = await confirmOv(
                        context,
                        title: 'Allow read-only Gmail access?',
                        message:
                            'Google will ask you to choose an account and allow '
                            '“View your email messages and settings”. OneVault uses it '
                            'only to find subscription receipts.',
                        confirmLabel: 'Continue',
                      );
                      if (ok) await ctrl.connect();
                    },
                  )
                else if (state.connection == GmailConnection.needsReconnect)
                  OvPrimaryButton(
                    key: const Key('gmail-reconnect'),
                    label: 'Reconnect Gmail',
                    onPressed: () => ctrl.connect(),
                  )
                else ...[
                  OvPrimaryButton(
                    key: const Key('gmail-scan'),
                    label: state.scanning ? 'Scanning…' : 'Scan now',
                    loading: state.scanning,
                    icon: Icons.search,
                    onPressed: () async {
                      await ctrl.scan();
                      final s = ref.read(gmailControllerProvider);
                      if (context.mounted && s.pending.isNotEmpty) {
                        await context.push(GmailRoutes.review);
                      }
                    },
                  ),
                  if (state.pending.isNotEmpty) ...[
                    const SizedBox(height: OvSpace.sm),
                    OvSecondaryButton(
                      label: 'Review ${state.pending.length} detected',
                      onPressed: () => context.push(GmailRoutes.review),
                    ),
                  ],
                ],
                if (state.connection != GmailConnection.disconnected) ...[
                  const SizedBox(height: OvSpace.sm),
                  OvSecondaryButton(
                    key: const Key('gmail-disconnect'),
                    label: 'Disconnect',
                    destructive: true,
                    onPressed: () async {
                      final ok = await confirmOv(
                        context,
                        title: 'Disconnect Gmail?',
                        message:
                            'OneVault will revoke its read-only access and clear the '
                            'review queue on this phone. Subscriptions you already '
                            'imported stay in your ledger.',
                        confirmLabel: 'Disconnect',
                        destructive: true,
                      );
                      if (ok) await ctrl.disconnect();
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: OvSpace.lg),
          Text(
            'While OneVault is in Google’s testing mode, only accounts added as test '
            'users can connect, and access may need to be renewed after 7 days.',
            style: OvType.mono(c.textSecondary, size: 12),
          ),
        ],
      ),
    );
  }
}
