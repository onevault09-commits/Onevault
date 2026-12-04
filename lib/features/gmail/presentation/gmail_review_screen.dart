import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../receipts/domain/draft_mapper.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../../subscriptions/application/subscription_actions.dart';
import '../../subscriptions/domain/subscription.dart';
import '../../subscriptions/presentation/sub_routes.dart';
import '../application/gmail_controller.dart';
import '../domain/gmail_models.dart';

/// Import review queue. Every item must be confirmed in the form.
class GmailReviewScreen extends ConsumerWidget {
  const GmailReviewScreen({super.key});

  Future<void> _review(
    BuildContext context,
    WidgetRef ref,
    GmailCandidate c,
  ) async {
    final ctrl = ref.read(gmailControllerProvider.notifier);
    final draft = draftFromExtraction(
      c.extraction,
      source: SubscriptionSource.gmail,
      fallbackCurrency: ref.read(preferredCurrencyProvider),
      today: ref.read(todayProvider),
      sourceRef: c.sourceRef,
      sourceLabel: 'From a Gmail receipt (${c.senderLabel})',
      onSaved: (_) async => ctrl.markImported(c),
    );
    await context.push(SubRoutes.create, extra: draft);
  }

  Future<void> _updatePrice(
    BuildContext context,
    WidgetRef ref,
    GmailCandidate c,
  ) async {
    final s = ref.read(subscriptionByIdProvider(c.matchedSubscriptionId!));
    final minor = c.extraction.amountMinor.value;
    if (s == null || minor == null) return;
    final ok = await confirmOv(
      context,
      title: 'Update ${s.serviceName} price?',
      message:
          'Your record says ${format(s.price)}. The latest email shows '
          '${format(Money(minor, s.currency))}. Only update it if this is correct.',
      confirmLabel: 'Update price',
    );
    if (!ok || !context.mounted) return;
    try {
      await ref
          .read(subscriptionActionsProvider)
          .update(s, s.copyWith(amountMinor: minor));
      ref.read(gmailControllerProvider.notifier).markImported(c);
      if (context.mounted) showOvSnack(context, 'Price updated.');
    } on AppException catch (e) {
      if (context.mounted) showOvSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final state = ref.watch(gmailControllerProvider);
    final items = state.pending;
    final tracked = state.candidates.length - items.length;
    return OvSubpageScaffold(
      title: 'Review imports',
      body: items.isEmpty
          ? Center(
              child: OvMessageView(
                icon: Icons.inbox_outlined,
                title: 'Nothing to review',
                body: tracked > 0
                    ? '$tracked detected subscriptions are already in your ledger.'
                    : 'Run a scan from Settings › Gmail to look for subscriptions.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(OvSpace.gutter),
              children: [
                Text(
                  'Detected from ${state.scannedCount} emails in the last $gmailSearchMonths months. '
                  'Review each one; nothing is added until you confirm it.',
                  style: TextStyle(color: c.textSecondary, fontSize: 14),
                ),
                if (tracked > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: OvSpace.xs),
                    child: Text(
                      '$tracked already tracked and hidden.',
                      style: OvType.mono(c.textSecondary, size: 12),
                    ),
                  ),
                const SizedBox(height: OvSpace.lg),
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: OvSpace.md),
                    child: _CandidateCard(
                      candidate: item,
                      onReview: () => _review(context, ref, item),
                      onUpdatePrice: item.status == CandidateStatus.priceDiffers
                          ? () => _updatePrice(context, ref, item)
                          : null,
                      onDismiss: () => ref
                          .read(gmailControllerProvider.notifier)
                          .dismiss(item),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _CandidateCard extends StatelessWidget {
  const _CandidateCard({
    required this.candidate,
    required this.onReview,
    required this.onDismiss,
    this.onUpdatePrice,
  });

  final GmailCandidate candidate;
  final VoidCallback onReview;
  final VoidCallback onDismiss;
  final VoidCallback? onUpdatePrice;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final x = candidate.extraction;
    final amount = x.amountMinor.value == null
        ? 'Amount not found'
        : format(Money(x.amountMinor.value!, x.currency.value ?? 'PKR'));
    final uncertain =
        !x.amountMinor.isCertain ||
        !x.currency.isCertain ||
        !x.interval.isCertain ||
        !x.merchant.isCertain;
    return OvCard(
      key: Key('gmail-candidate-${candidate.merchant}'),
      highlighted: candidate.status == CandidateStatus.priceDiffers,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              OvMonogram(text: candidate.merchant, size: 44),
              const SizedBox(width: OvSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      candidate.merchant,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      [
                        candidate.senderLabel,
                        if (candidate.messageDate != null)
                          candidate.messageDate!.display(),
                        if (candidate.occurrences > 1)
                          '${candidate.occurrences} emails',
                      ].join(' · '),
                      style: OvType.mono(c.textSecondary, size: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: OvSpace.md),
          Wrap(
            spacing: OvSpace.xs,
            runSpacing: OvSpace.xs,
            children: [
              OvTag(amount),
              if (x.interval.value != null) OvTag(x.interval.value!.label),
              if (x.isTrial) const OvTag('Free trial', accent: true),
              if (uncertain) const OvTag('Needs checking', accent: true),
              if (candidate.status == CandidateStatus.priceDiffers)
                const OvTag('Price differs', accent: true),
            ],
          ),
          const SizedBox(height: OvSpace.md),
          if (onUpdatePrice != null) ...[
            OvPrimaryButton(
              label: 'Update recorded price',
              onPressed: onUpdatePrice,
            ),
            const SizedBox(height: OvSpace.sm),
          ] else ...[
            OvPrimaryButton(
              key: Key('gmail-review-${candidate.merchant}'),
              label: 'Review and import',
              onPressed: onReview,
            ),
            const SizedBox(height: OvSpace.sm),
          ],
          OvSecondaryButton(
            key: Key('gmail-dismiss-${candidate.merchant}'),
            label: 'Not a subscription',
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
