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

/// Opt-in and privacy disclosure for the AI assistant.
class AiSettingsScreen extends ConsumerWidget {
  const AiSettingsScreen({super.key});

  static const sent = [
    'Service names and plans (emails, links and long numbers removed)',
    'Prices, currencies, billing cycles, statuses and dates',
    'Totals and category figures calculated on your phone',
    'Your question, or a receipt’s text when you tap “Ask AI” (long numbers masked)',
  ];
  static const notSent = [
    'Your email address or name',
    'Notes and websites you saved',
    'Receipt photos or PDF files',
    'Anything from Gmail',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final profile = ref.watch(profileProvider).value;
    final enabled = profile?.aiEnabled ?? false;

    Widget bullet(String t) => Padding(
      padding: const EdgeInsets.only(bottom: OvSpace.xs),
      child: Text(
        '— $t',
        style: TextStyle(color: c.textPrimary, fontSize: 14, height: 1.4),
      ),
    );

    return OvSubpageScaffold(
      title: 'AI assistant',
      body: ListView(
        padding: const EdgeInsets.all(OvSpace.gutter),
        children: [
          OvGroup(
            children: [
              OvRow(
                icon: Icons.chat_bubble_outline,
                title: 'Use the AI assistant',
                subtitle: enabled ? 'On' : 'Off (default)',
                trailing: Switch(
                  key: const Key('ai-toggle'),
                  value: enabled,
                  onChanged: profile == null
                      ? null
                      : (v) async {
                          if (v) {
                            final ok = await confirmOv(
                              context,
                              title: 'Turn on the AI assistant?',
                              message:
                                  'When you ask a question, a summary of your '
                                  'subscriptions is sent to Google’s Gemini model through '
                                  'Firebase AI Logic. Answers may be wrong — check '
                                  'important details.',
                              confirmLabel: 'Turn on',
                            );
                            if (!ok) return;
                          }
                          try {
                            await ref.read(profileActionsProvider).update({
                              'aiEnabled': v,
                            });
                          } on AppException catch (e) {
                            if (context.mounted) {
                              showOvSnack(context, e.message, error: true);
                            }
                          }
                        },
                ),
              ),
            ],
          ),
          const OvSectionLabel(
            'Sent only when you ask',
            padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
          ),
          for (final s in sent) bullet(s),
          const OvSectionLabel(
            'Never sent',
            padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
          ),
          for (final s in notSent) bullet(s),
          const OvSectionLabel(
            'How it works',
            padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
          ),
          Text(
            'Provider: Google Gemini via Firebase AI Logic. Totals, dates and currencies '
            'are always calculated on your phone; the AI only explains them. Amounts in an '
            'answer that are not in your ledger are flagged as unverified. The AI cannot '
            'cancel subscriptions or send email.',
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 14,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
