import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../subscriptions/domain/subscription.dart';
import '../domain/cancellation.dart';
import 'assistant_routes.dart';

/// Opens an external link; injectable so tests do not launch anything.
final urlOpenerProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// "How to cancel" on the subscription detail screen.
class CancellationSection extends ConsumerWidget {
  const CancellationSection({super.key, required this.subscription});
  final Subscription subscription;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final guide = CancellationGuide.forSubscription(subscription);
    return Column(
      key: const Key('cancellation-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OvSectionLabel(
          'How to cancel',
          padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
        ),
        OvCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                guide.curated
                    ? 'Steps for ${subscription.serviceName}. Providers change their pages, so '
                          'confirm on their site.'
                    : 'General steps. Search ${subscription.serviceName}’s help centre for '
                          '“cancel subscription” for exact instructions.',
                style: TextStyle(color: c.textSecondary, fontSize: 13.5),
              ),
              const SizedBox(height: OvSpace.md),
              for (var i = 0; i < guide.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: OvSpace.xs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 22,
                        child: Text(
                          '${i + 1}',
                          style: OvType.mono(c.textSecondary, size: 12.5),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          guide.steps[i],
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: OvSpace.md),
              if (guide.manageUrl != null) ...[
                OvSecondaryButton(
                  key: const Key('cancel-open-official'),
                  label: 'Open official ${subscription.serviceName} page',
                  icon: Icons.open_in_new,
                  onPressed: () async {
                    final ok = await ref.read(urlOpenerProvider)(
                      guide.manageUrl!,
                    );
                    if (!ok && context.mounted) {
                      showOvSnack(
                        context,
                        'Could not open the page.',
                        error: true,
                      );
                    }
                  },
                ),
                const SizedBox(height: OvSpace.sm),
              ],
              OvSecondaryButton(
                key: const Key('cancel-write-email'),
                label: 'Write cancellation email',
                icon: Icons.edit_outlined,
                onPressed: () =>
                    context.push(AssistantRoutes.cancel(subscription.id)),
              ),
              const SizedBox(height: OvSpace.sm),
              Text(
                'OneVault never cancels anything for you. After you cancel with the '
                'provider, use “Mark as cancelled” below.',
                style: OvType.mono(c.textSecondary, size: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
