import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../application/ledger_providers.dart';
import '../application/subscription_actions.dart';
import '../data/subscription_repository.dart';
import '../domain/billing.dart';
import '../domain/detection.dart';
import '../domain/renewal_info.dart';
import '../domain/subscription.dart';
import '../domain/subscription_event.dart';
import 'detail_extras.dart';
import 'sub_routes.dart';

class SubscriptionDetailScreen extends ConsumerWidget {
  const SubscriptionDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(subscriptionsProvider).isLoading;
    final s = ref.watch(subscriptionByIdProvider(id));
    if (s == null) {
      return OvSubpageScaffold(
        title: 'Subscription',
        body: loading
            ? const OvLoadingView()
            : const Center(
                child: OvMessageView(
                  icon: Icons.search_off,
                  title: 'Subscription not found',
                  body: 'It may have been deleted on another device.',
                ),
              ),
      );
    }
    return _Detail(s: s);
  }
}

class _Detail extends ConsumerWidget {
  const _Detail({required this.s});
  final Subscription s;

  Future<void> _run(
    BuildContext context,
    Future<WriteResult?> Function() op,
    String done,
  ) async {
    try {
      final r = await op();
      if (!context.mounted) return;
      showOvSnack(
        context,
        r == WriteResult.queuedOffline ? '$done Will sync when online.' : done,
      );
    } on AppException catch (e) {
      if (context.mounted) showOvSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    final today = ref.watch(todayProvider);
    final actions = ref.read(subscriptionActionsProvider);
    final events = ref.watch(subscriptionEventsProvider(s.id));
    final renewal = RenewalInfo.of(s, today);
    final all = ref.watch(subscriptionsProvider).value ?? const [];
    final dups = findPossibleDuplicates(s, all);
    final recent = recentPriceChange(events.value ?? const [], today);
    final trialReview = Billing.trialNeedsReview(s, today);

    return OvSubpageScaffold(
      title: 'Subscription',
      actions: [
        IconButton(
          key: const Key('detail-edit'),
          tooltip: 'Edit',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => context.push(SubRoutes.edit(s.id)),
        ),
      ],
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          OvSpace.gutter,
          OvSpace.sm,
          OvSpace.gutter,
          OvSpace.xxxl,
        ),
        children: [
          Row(
            children: [
              OvMonogram(text: s.serviceName, size: 60),
              const SizedBox(width: OvSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.serviceName, style: t.headlineSmall),
                    if (s.plan.isNotEmpty)
                      Text(
                        s.plan,
                        style: OvType.mono(c.textSecondary, size: 13),
                      ),
                    const SizedBox(height: OvSpace.xs),
                    Wrap(
                      spacing: OvSpace.xs,
                      runSpacing: OvSpace.xs,
                      children: [
                        OvTag(
                          s.status.label,
                          accent: s.status == SubscriptionStatus.trial,
                        ),
                        OvTag(s.category.label),
                        if (s.archived) const OvTag('Archived'),
                        if (s.source != SubscriptionSource.manual)
                          OvTag(
                            s.source == SubscriptionSource.gmail
                                ? 'From Gmail'
                                : 'From receipt',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: OvSpace.xl),
          OvCard(
            padding: const EdgeInsets.all(OvSpace.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('PRICE', style: OvType.label(c.textSecondary, size: 12)),
                const SizedBox(height: OvSpace.sm),
                Text(
                  format(s.price),
                  style: OvType.displayFigure(c.textPrimary, size: 36),
                ),
                Text(
                  'per ${s.interval.per} · ${s.currency}',
                  style: OvType.mono(c.textSecondary, size: 13),
                ),
                if (s.interval != BillingInterval.monthly)
                  Text(
                    '≈ ${format(Money(Billing.monthlyEquivalentMinor(s.amountMinor, s.interval), s.currency))} per month',
                    style: OvType.mono(c.textSecondary, size: 13),
                  ),
                const SizedBox(height: OvSpace.lg),
                Divider(color: c.border),
                const SizedBox(height: OvSpace.md),
                ...switch (renewal) {
                  UpcomingRenewal r => [
                    _Fact(
                      label: r.dateLabel,
                      value: r.date.display(),
                      urgent: r.isUrgent,
                    ),
                    _Fact(
                      key: const Key('detail-days-left'),
                      label: 'Days left',
                      value: r.daysValue,
                      urgent: r.isUrgent,
                    ),
                  ],
                  TrialAwaitingConfirmation r => [
                    _Fact(
                      label: 'First charge',
                      value: '${r.firstCharge.display()} · unconfirmed',
                      urgent: true,
                    ),
                  ],
                  RenewalStopped r => [
                    _Fact(
                      key: const Key('detail-renewal-stopped'),
                      label: 'Renewals',
                      value: '${r.label} · ${r.explanation}',
                    ),
                  ],
                },
                if (s.trialEndDate != null)
                  _Fact(label: 'Trial ends', value: s.trialEndDate!.display()),
                _Fact(label: 'Started', value: s.startDate.display()),
                _Fact(label: 'Billing cycle', value: s.interval.label),
                _Fact(
                  label: 'Per year',
                  value: format(
                    Money(
                      Billing.yearlyEquivalentMinor(s.amountMinor, s.interval),
                      s.currency,
                    ),
                  ),
                ),
                if (s.cancelledOn != null)
                  _Fact(label: 'Cancelled on', value: s.cancelledOn!.display()),
                if (s.pausedOn != null)
                  _Fact(label: 'Paused on', value: s.pausedOn!.display()),
              ],
            ),
          ),
          if (trialReview) ...[
            const SizedBox(height: OvSpace.md),
            OvCard(
              highlighted: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'The free trial ended on ${s.trialEndDate!.display()}. OneVault has '
                    'not changed anything. What happened?',
                    style: TextStyle(color: c.textPrimary, fontSize: 14),
                  ),
                  const SizedBox(height: OvSpace.md),
                  OvPrimaryButton(
                    key: const Key('trial-converted'),
                    label: 'It became a paid subscription',
                    onPressed: () => _run(
                      context,
                      () => actions.confirmTrialConverted(s),
                      'Marked as paid.',
                    ),
                  ),
                  const SizedBox(height: OvSpace.sm),
                  OvSecondaryButton(
                    label: 'I cancelled it',
                    onPressed: () => _run(
                      context,
                      () => actions.markCancelled(s),
                      'Marked as cancelled.',
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (recent != null) ...[
            const SizedBox(height: OvSpace.md),
            _Warning(
              icon: recent.isIncrease ? Icons.trending_up : Icons.trending_down,
              text:
                  'Price ${recent.isIncrease ? 'increased' : 'decreased'} from '
                  '${format(Money(recent.previousMinor, recent.currency))} to '
                  '${format(Money(recent.newMinor, recent.currency))} '
                  '(${recent.changePermille > 0 ? '+' : ''}${(recent.changePermille / 10).toStringAsFixed(1)}%).',
              accent: recent.isIncrease,
            ),
          ],
          if (dups.isNotEmpty && s.status != SubscriptionStatus.cancelled) ...[
            const SizedBox(height: OvSpace.md),
            _Warning(
              key: const Key('detail-duplicate-warning'),
              icon: Icons.copy_all_outlined,
              text:
                  'Possible duplicate of ${dups.first.existing.serviceName}'
                  '${dups.first.existing.plan.isEmpty ? '' : ' (${dups.first.existing.plan})'}. '
                  'Check whether you are paying twice.',
              accent: true,
              onTap: () =>
                  context.push(SubRoutes.detail(dups.first.existing.id)),
            ),
          ],
          ...detailExtraSections(context, ref, s),
          const OvSectionLabel(
            'Actions',
            padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
          ),
          OvGroup(
            children: [
              if (s.status == SubscriptionStatus.active ||
                  s.status == SubscriptionStatus.trial)
                OvRow(
                  key: const Key('detail-pause'),
                  icon: Icons.pause_circle_outline,
                  title: 'Pause',
                  subtitle: 'Stop reminders and spending totals',
                  onTap: () => _run(context, () => actions.pause(s), 'Paused.'),
                ),
              if (s.status == SubscriptionStatus.paused)
                OvRow(
                  key: const Key('detail-resume'),
                  icon: Icons.play_circle_outline,
                  title: 'Resume',
                  onTap: () =>
                      _run(context, () => actions.resume(s), 'Resumed.'),
                ),
              if (s.status != SubscriptionStatus.cancelled)
                OvRow(
                  key: const Key('detail-mark-cancelled'),
                  icon: Icons.cancel_outlined,
                  title: 'Mark as cancelled',
                  subtitle: 'After you cancel with the provider',
                  onTap: () async {
                    final ok = await confirmOv(
                      context,
                      title: 'Mark as cancelled?',
                      message:
                          'This only updates your OneVault records. It does '
                          'not cancel anything with ${s.serviceName}. Make sure you '
                          'cancelled with the provider first.',
                      confirmLabel: 'Mark as cancelled',
                    );
                    if (ok && context.mounted) {
                      await _run(
                        context,
                        () => actions.markCancelled(s),
                        'Marked as cancelled.',
                      );
                    }
                  },
                ),
              if (s.status == SubscriptionStatus.cancelled)
                OvRow(
                  key: const Key('detail-reactivate'),
                  icon: Icons.restart_alt,
                  title: 'Reactivate',
                  onTap: () => _run(
                    context,
                    () => actions.reactivate(s),
                    'Reactivated.',
                  ),
                ),
              OvRow(
                key: const Key('detail-archive'),
                icon: s.archived
                    ? Icons.unarchive_outlined
                    : Icons.archive_outlined,
                title: s.archived ? 'Restore from archive' : 'Archive',
                subtitle: s.archived
                    ? null
                    : 'Hide from your lists, keep the history',
                onTap: () => _run(
                  context,
                  () => actions.setArchived(s, !s.archived),
                  s.archived ? 'Restored.' : 'Archived.',
                ),
              ),
              OvRow(
                key: const Key('detail-delete'),
                icon: Icons.delete_outline,
                title: 'Delete',
                subtitle: 'Remove the record and its history',
                destructive: true,
                onTap: () async {
                  final ok = await confirmOv(
                    context,
                    title: 'Delete ${s.serviceName}?',
                    message:
                        'The subscription and its history will be removed '
                        'from OneVault. This cannot be undone. It does not cancel '
                        'the subscription with the provider.',
                    confirmLabel: 'Delete',
                    destructive: true,
                  );
                  if (!ok || !context.mounted) return;
                  final router = GoRouter.of(context);
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    router.pop();
                    await actions.delete(s);
                    messenger.showSnackBar(
                      SnackBar(content: Text('${s.serviceName} deleted.')),
                    );
                  } on AppException catch (e) {
                    messenger.showSnackBar(SnackBar(content: Text(e.message)));
                  }
                },
              ),
            ],
          ),
          if ((s.notes ?? '').isNotEmpty || (s.website ?? '').isNotEmpty) ...[
            const OvSectionLabel(
              'Notes',
              padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
            ),
            if ((s.website ?? '').isNotEmpty)
              Text(s.website!, style: OvType.mono(c.textSecondary, size: 13)),
            if ((s.notes ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: OvSpace.xs),
                child: Text(s.notes!, style: t.bodyMedium),
              ),
          ],
          const OvSectionLabel(
            'History',
            padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
          ),
          events.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(OvSpace.lg),
              child: OvDotsLoader(),
            ),
            error: (e, _) => Text(
              'History unavailable offline.',
              style: TextStyle(color: c.textSecondary),
            ),
            data: (list) => _Timeline(events: list),
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({
    super.key,
    required this.label,
    required this.value,
    this.urgent = false,
  });
  final String label;
  final String value;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: TextStyle(color: c.textSecondary, fontSize: 14),
            ),
          ),
          Expanded(
            flex: 7,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: OvUrgentText(
                value,
                urgent: urgent,
                size: 13.5,
                color: c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning({
    super.key,
    required this.icon,
    required this.text,
    this.accent = false,
    this.onTap,
  });
  final IconData icon;
  final String text;
  final bool accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return OvCard(
      highlighted: accent,
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: accent ? c.accent : c.textPrimary),
          const SizedBox(width: OvSpace.md),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: c.textPrimary, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.events});
  final List<SubscriptionEvent> events;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    if (events.isEmpty) {
      return Text('No history yet.', style: TextStyle(color: c.textSecondary));
    }
    final fmt = DateFormat('dd MMM yyyy, HH:mm');
    return Column(
      children: [
        for (var i = 0; i < events.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 20,
                  child: Column(
                    children: [
                      const SizedBox(height: 6),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == 0 ? c.textPrimary : null,
                          border: Border.all(color: c.textPrimary),
                        ),
                      ),
                      if (i < events.length - 1)
                        Expanded(child: Container(width: 1, color: c.border)),
                    ],
                  ),
                ),
                const SizedBox(width: OvSpace.sm),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: OvSpace.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _title(events[i]),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        if (events[i].note != null)
                          Text(
                            events[i].note!,
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        Text(
                          events[i].at == null
                              ? 'Pending sync'
                              : fmt.format(events[i].at!.toLocal()),
                          style: OvType.mono(c.textSecondary, size: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _title(SubscriptionEvent e) {
    if (e.type == EventType.priceChanged &&
        e.amountMinor != null &&
        e.currency != null) {
      final to = format(Money(e.amountMinor!, e.currency!));
      if (e.previousAmountMinor == null) return 'Price set to $to';
      return 'Price ${format(Money(e.previousAmountMinor!, e.currency!))} → $to';
    }
    if ((e.type == EventType.created || e.type == EventType.imported) &&
        e.amountMinor != null &&
        e.currency != null) {
      return '${e.type.label} at ${format(Money(e.amountMinor!, e.currency!))}';
    }
    return e.type.label;
  }
}
