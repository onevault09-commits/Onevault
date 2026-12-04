import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../application/report_actions.dart';

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  bool _busy = false;

  Future<void> _share() async {
    final report = ref.read(monthlyReportProvider).value;
    if (report == null || _busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(reportActionsProvider).sharePdf(report);
    } on AppException catch (e) {
      if (mounted) showOvSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final today = ref.watch(todayProvider);
    final month = ref.watch(reportMonthProvider);
    final report = ref.watch(monthlyReportProvider);
    final months = [for (var i = 0; i < 12; i++) YearMonth.of(today).add(-i)];
    return OvSubpageScaffold(
      title: 'Monthly report',
      bottom: OvPrimaryButton(
        key: const Key('report-share'),
        label: 'Share PDF',
        icon: Icons.ios_share,
        loading: _busy,
        onPressed: report.hasValue ? _share : null,
      ),
      body: report.when(
        loading: () => const OvLoadingView(),
        error: (e, _) => const OvMessageView(
          icon: Icons.error_outline,
          title: 'Report unavailable',
          isError: true,
        ),
        data: (r) {
          final x = r.insights;
          return ListView(
            padding: const EdgeInsets.only(bottom: OvSpace.xxl),
            children: [
              const SizedBox(height: OvSpace.sm),
              OvPillTabs<YearMonth>(
                options: months,
                selected: month,
                labelOf: (m) => '${m.short()} ${m.year}',
                onSelected: ref.read(reportMonthProvider.notifier).set,
              ),
              Padding(
                padding: const EdgeInsets.all(OvSpace.gutter),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      month.long().toUpperCase(),
                      style: OvType.wordmark(c.textPrimary, size: 24),
                    ),
                    const SizedBox(height: OvSpace.sm),
                    Text(
                      'Calculated on your device from your ledger. Includes charges scheduled '
                      'for the rest of the month.',
                      style: OvType.mono(c.textSecondary, size: 12),
                    ),
                    const OvSectionLabel(
                      'Totals by currency',
                      padding: EdgeInsets.only(
                        top: OvSpace.xl,
                        bottom: OvSpace.sm,
                      ),
                    ),
                    if (x.byCurrency.isEmpty)
                      Text(
                        'No charges this month.',
                        style: TextStyle(color: c.textSecondary),
                      )
                    else
                      OvGroup(
                        children: [
                          for (final cur in x.byCurrency.values)
                            OvRow(
                              key: Key('report-total-${cur.currency}'),
                              icon: Icons.payments_outlined,
                              title: format(cur.total, forceDecimals: true),
                              subtitle:
                                  '${cur.currency} · run rate ${format(cur.runRateMonthly)}/mo',
                            ),
                        ],
                      ),
                    const OvSectionLabel(
                      'Subscriptions',
                      padding: EdgeInsets.only(
                        top: OvSpace.xl,
                        bottom: OvSpace.sm,
                      ),
                    ),
                    Text(
                      '${x.activeCount} active · ${plural(x.trialCount, 'trial')} · ${x.newInPeriod.length} new · '
                      '${x.cancelledInPeriod.length} cancelled · ${plural(x.priceChanges.length, 'price change')}',
                      style: OvType.mono(c.textPrimary, size: 13),
                    ),
                    if (x.upcoming.isNotEmpty) ...[
                      const OvSectionLabel(
                        'Upcoming renewals',
                        padding: EdgeInsets.only(
                          top: OvSpace.xl,
                          bottom: OvSpace.sm,
                        ),
                      ),
                      for (final (s, d) in x.upcoming.take(5))
                        Text(
                          '${d.displayShort()}  ${s.serviceName}  ${format(s.price)}',
                          style: OvType.mono(c.textSecondary, size: 12.5),
                        ),
                    ],
                    for (final cur in x.byCurrency.values)
                      if (cur.categories.isNotEmpty) ...[
                        OvSectionLabel(
                          'Categories · ${cur.currency}',
                          padding: const EdgeInsets.only(
                            top: OvSpace.xl,
                            bottom: OvSpace.sm,
                          ),
                        ),
                        for (final s in cur.categories)
                          Text(
                            '${s.category.label}  ${s.percent}%  ${format(Money(s.monthlyMinor, cur.currency))}',
                            style: OvType.mono(c.textSecondary, size: 12.5),
                          ),
                      ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
