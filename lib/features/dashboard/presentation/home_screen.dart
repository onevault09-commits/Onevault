import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../subscriptions/presentation/widgets/ledger_error_view.dart';
import '../../subscriptions/presentation/sub_routes.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_charts.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../authentication/application/auth_providers.dart';
import '../../settings/domain/user_profile.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../../subscriptions/domain/subscription.dart';
import '../../subscriptions/presentation/widgets/subscription_tile.dart';
import '../domain/dashboard_summary.dart';
import 'home_extras.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(dashboardProvider);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: summary.when(
          loading: () => const OvLoadingView(message: 'Loading your ledger'),
          error: (e, _) => LedgerErrorView(
            error: e,
            onRetry: () {
              ref.invalidate(subscriptionsProvider);
              ref.invalidate(unreadableSubscriptionsProvider);
            },
          ),
          data: (s) => _Dashboard(summary: s),
        ),
      ),
    );
  }
}

class _Dashboard extends ConsumerWidget {
  const _Dashboard({required this.summary});
  final DashboardSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final today = ref.watch(todayProvider);
    final all =
        ref.watch(subscriptionsProvider).value ?? const <Subscription>[];
    final compact =
        ref.watch(profileProvider).value?.defaultView == DefaultView.compact;
    final listed = applyLedgerFilter(all, const LedgerFilter(), today);
    final empty = listed.isEmpty;
    void openList([SubscriptionStatus? status]) {
      ref.read(ledgerFilterProvider.notifier)
        ..reset()
        ..setStatus(status);
      context.push(SubRoutes.list);
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: OvSpace.xxxl),
      children: [
        OvPageHeader(
          subtitle: '',
          subtitleLines: const ['Subscriptions', 'under control'],
          actions: [
            IconButton(
              tooltip: 'Search subscriptions',
              icon: const Icon(Icons.search, size: 26),
              onPressed: () {
                ref.read(ledgerFilterProvider.notifier).reset();
                context.push(SubRoutes.list, extra: true);
              },
            ),
            ...homeHeaderActions(context, ref),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: OvSpace.gutter),
          child: _SpendCard(summary: summary),
        ),
        const SizedBox(height: OvSpace.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: OvSpace.gutter),
          child: Row(
            children: [
              Expanded(
                child: StatusCountTile(
                  count: summary.activeCount,
                  label: 'Active',
                  glyph: _Dot(filled: true, color: c.textPrimary),
                  onTap: () => openList(SubscriptionStatus.active),
                ),
              ),
              const SizedBox(width: OvSpace.sm),
              Expanded(
                child: StatusCountTile(
                  count: summary.trialCount,
                  label: 'Trials',
                  glyph: _Dot(filled: false, color: c.textPrimary),
                  onTap: () => openList(SubscriptionStatus.trial),
                ),
              ),
              const SizedBox(width: OvSpace.sm),
              Expanded(
                child: StatusCountTile(
                  count: summary.cancelledCount,
                  label: 'Cancelled',
                  glyph: Icon(Icons.close, size: 16, color: c.textPrimary),
                  onTap: () => openList(SubscriptionStatus.cancelled),
                ),
              ),
            ],
          ),
        ),
        for (final t in summary.trialsNeedingReview)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpace.gutter,
              OvSpace.md,
              OvSpace.gutter,
              0,
            ),
            child: OvCard(
              highlighted: true,
              onTap: () => context.push(SubRoutes.detail(t.id)),
              child: Row(
                children: [
                  Icon(Icons.hourglass_bottom, color: c.accent),
                  const SizedBox(width: OvSpace.md),
                  Expanded(
                    child: Text(
                      '${t.serviceName} trial ended on ${t.trialEndDate!.display()}. '
                      'Did it convert to paid or did you cancel? Tap to update.',
                      style: TextStyle(color: c.textPrimary, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ...homeExtraCards(context, ref),
        if ((ref.watch(unreadableSubscriptionsProvider).value ?? 0) > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpace.gutter,
              OvSpace.md,
              OvSpace.gutter,
              0,
            ),
            child: OvCard(
              key: const Key('home-unreadable'),
              highlighted: true,
              child: Text(
                '${plural(ref.watch(unreadableSubscriptionsProvider).value!, 'stored record')} '
                'could not be read by this version of OneVault (probably '
                'created by an older build). It is not shown, changed or '
                'deleted.',
                style: TextStyle(color: c.textPrimary, fontSize: 14),
              ),
            ),
          ),
        OvSectionLabel(
          'Your subscriptions',
          actionLabel: empty ? null : 'See all',
          onAction: empty ? null : () => openList(),
        ),
        if (empty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: OvSpace.gutter),
            child: OvCard(
              child: Column(
                children: [
                  const OvMessageView(
                    icon: Icons.add,
                    title: 'Nothing tracked yet',
                    body:
                        'Add a subscription, bill or free trial to see '
                        'renewals and spending here.',
                  ),
                  OvPrimaryButton(
                    key: const Key('home-add-first'),
                    label: 'Add subscription',
                    icon: Icons.add,
                    onPressed: () => context.push(SubRoutes.create),
                  ),
                ],
              ),
            ),
          )
        else
          for (final s in listed.take(6))
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpace.gutter,
                0,
                OvSpace.gutter,
                OvSpace.sm,
              ),
              child: SubscriptionTile(
                subscription: s,
                today: today,
                compact: compact,
                onTap: () => context.push(SubRoutes.detail(s.id)),
              ),
            ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.filled, required this.color});
  final bool filled;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: filled ? color : null,
      border: Border.all(color: color, width: 1.2),
    ),
  );
}

class _SpendCard extends StatelessWidget {
  const _SpendCard({required this.summary});
  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final change = summary.billedChangePermille;
    final others = summary.otherCurrencies;
    final values = summary.history
        .map((m) => m.minorIn(summary.primaryCurrency))
        .toList();
    final labels = summary.history.map((m) => m.month.letter()).toList();
    final headline = format(summary.headline);
    return OvCard(
      padding: const EdgeInsets.all(OvSpace.xl),
      child: LayoutBuilder(
        builder: (context, box) {
          final narrow =
              box.maxWidth < 330 ||
              MediaQuery.textScalerOf(context).scale(1) > 1.3;
          final figure = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MONTHLY SPEND',
                style: OvType.label(c.textSecondary, size: 12),
              ),
              const SizedBox(height: OvSpace.md),
              Semantics(
                label: 'Monthly spend $headline',
                child: ExcludeSemantics(
                  child: Text(
                    headline,
                    style: OvType.displayFigure(c.textPrimary, size: 38),
                  ),
                ),
              ),
              for (final m in others)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '+ ${format(m)}',
                    style: OvType.mono(c.textPrimary, size: 14),
                  ),
                ),
              const SizedBox(height: OvSpace.sm),
              if (change != null)
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text:
                            '${change >= 0 ? '↑' : '↓'} ${(change.abs() / 10).toStringAsFixed(change.abs() % 10 == 0 ? 0 : 1)}%',
                        style: TextStyle(
                          color: change > 0 ? c.accentText : c.textPrimary,
                        ),
                      ),
                      const TextSpan(text: '  vs last month'),
                    ],
                  ),
                  style: OvType.mono(c.textSecondary, size: 12.5),
                )
              else
                Text(
                  others.isEmpty
                      ? 'Paid subscriptions, per month'
                      : 'Totals kept per currency',
                  style: OvType.mono(c.textSecondary, size: 12.5),
                ),
            ],
          );
          final chart = OvBarSpark(
            values: values,
            labels: labels,
            semanticLabel:
                'Billed per month in ${summary.primaryCurrency}, last six months',
          );
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                figure,
                const SizedBox(height: OvSpace.lg),
                chart,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(flex: 6, child: figure),
              const SizedBox(width: OvSpace.md),
              Expanded(flex: 4, child: chart),
            ],
          );
        },
      ),
    );
  }
}
