import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_charts.dart';
import '../../../core/widgets/text_measure.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../subscriptions/presentation/sub_routes.dart';
import '../application/insights_providers.dart';
import '../domain/insights.dart';
import 'report_routes.dart';

class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insights = ref.watch(insightsProvider);
    final range = ref.watch(insightRangeProvider);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: insights.when(
          loading: () => const OvLoadingView(message: 'Calculating insights'),
          error: (e, _) => const OvMessageView(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load insights',
            isError: true,
          ),
          data: (x) => ListView(
            padding: const EdgeInsets.only(bottom: OvSpace.xxxl),
            children: [
              OvPageHeader(
                subtitle: 'Insights',
                actions: [
                  IconButton(
                    key: const Key('insights-report'),
                    tooltip: 'Monthly report',
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 26),
                    onPressed: () => context.push(ReportRoutes.monthly),
                  ),
                ],
              ),
              OvPillTabs<InsightRange>(
                options: InsightRange.values,
                selected: range,
                labelOf: (r) => r.label,
                onSelected: ref.read(insightRangeProvider.notifier).set,
              ),
              if (x.byCurrency.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: OvSpace.xxl),
                  child: OvMessageView(
                    icon: Icons.bar_chart_outlined,
                    title: 'Not enough data yet',
                    body: 'Insights appear once you add subscriptions.',
                  ),
                )
              else
                _Body(insights: x),
            ],
          ),
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.insights});
  final Insights insights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final chosen = ref.watch(insightCurrencyProvider);
    final currency = chosen != null && insights.byCurrency.containsKey(chosen)
        ? chosen
        : insights.primaryCurrency;
    final cur =
        insights.byCurrency[currency] ?? insights.byCurrency.values.first;
    final x = insights;
    final change = cur.changePermille;
    String pct(int permille) =>
        '${(permille.abs() / 10).toStringAsFixed(permille.abs() % 10 == 0 ? 0 : 1)}%';
    final series = cur.series.map((e) => e.$2).toList();

    Widget pad(Widget w) => Padding(
      padding: const EdgeInsets.fromLTRB(
        OvSpace.gutter,
        OvSpace.md,
        OvSpace.gutter,
        0,
      ),
      child: w,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (x.byCurrency.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: OvSpace.md),
            child: OvPillTabs<String>(
              options: x.byCurrency.keys.toList()..sort(),
              selected: cur.currency,
              labelOf: (s) => s,
              onSelected: ref.read(insightCurrencyProvider.notifier).set,
            ),
          ),
        if (x.byCurrency.length > 1)
          pad(
            Text(
              'Each currency is shown separately; amounts are never converted or combined.',
              style: OvType.mono(c.textSecondary, size: 12),
            ),
          ),
        pad(
          OvCard(
            key: const Key('insights-total'),
            padding: const EdgeInsets.all(OvSpace.xl),
            child: LayoutBuilder(
              builder: (context, box) {
                // Stack the figure above the chart when it would otherwise
                // wrap (long amounts, narrow screens or large text).
                final narrow =
                    box.maxWidth < 330 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
                    format(cur.total).length > 8;
                final figure = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TOTAL SPEND',
                      style: OvType.label(c.textSecondary, size: 12),
                    ),
                    const SizedBox(height: OvSpace.md),
                    Semantics(
                      label: 'Total spend ${format(cur.total)}',
                      child: ExcludeSemantics(
                        child: Text(
                          format(cur.total),
                          style: OvType.displayFigure(c.textPrimary, size: 36),
                        ),
                      ),
                    ),
                    Text(
                      '${x.from.display()} – ${x.to.display()}\nincl. scheduled charges',
                      style: OvType.mono(c.textSecondary, size: 11.5),
                    ),
                    const SizedBox(height: OvSpace.sm),
                    if (change != null)
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${change >= 0 ? '↑' : '↓'} ${pct(change)}',
                              style: TextStyle(
                                color: change > 0
                                    ? c.accentText
                                    : c.textPrimary,
                              ),
                            ),
                            const TextSpan(text: '  vs previous period'),
                          ],
                        ),
                        style: OvType.mono(c.textSecondary, size: 12.5),
                      ),
                  ],
                );
                final chart = OvBarSpark(
                  values: series,
                  labels: cur.series.map((e) => e.$1.letter()).toList(),
                  semanticLabel:
                      'Billed per month in ${cur.currency}: ${[for (final e in cur.series) '${e.$1.short()} ${format(Money(e.$2, cur.currency))}'].join(', ')}',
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
          ),
        ),
        pad(
          LayoutBuilder(
            builder: (context, box) {
              final active = OvCard(
                semanticLabel: '${x.activeCount} active subscriptions',
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ACTIVE',
                        style: OvType.label(c.textSecondary, size: 11),
                      ),
                      const SizedBox(height: OvSpace.sm),
                      Text(
                        '${x.activeCount}',
                        style: OvType.displayFigure(c.textPrimary, size: 32),
                      ),
                      Text(
                        '${x.trialCount} trial · ${x.pausedCount} paused',
                        style: OvType.mono(c.textSecondary, size: 12),
                      ),
                    ],
                  ),
                ),
              );
              final average = OvCard(
                semanticLabel: 'Average monthly ${format(cur.averageMonthly)}',
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AVG MONTHLY',
                        style: OvType.label(c.textSecondary, size: 11),
                      ),
                      const SizedBox(height: OvSpace.sm),
                      Text(
                        format(cur.averageMonthly),
                        style: OvType.displayFigure(c.textPrimary, size: 26),
                      ),
                      Text(
                        'Now ${format(cur.runRateMonthly)}/mo',
                        style: OvType.mono(c.textSecondary, size: 12),
                      ),
                    ],
                  ),
                ),
              );
              // Side by side only when the average figure fits on one line
              // in half the width; otherwise each tile takes the full width
              // so the amount never breaks inside the number.
              final half = (box.maxWidth - OvSpace.sm) / 2 - OvSpace.lg * 2;
              final fits =
                  measureTextWidth(
                    context,
                    format(cur.averageMonthly),
                    OvType.displayFigure(c.textPrimary, size: 26),
                  ) <=
                  half;
              if (!fits) {
                return Column(
                  key: const Key('insights-tiles-stacked'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    active,
                    const SizedBox(height: OvSpace.sm),
                    average,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: active),
                  const SizedBox(width: OvSpace.sm),
                  Expanded(child: average),
                ],
              );
            },
          ),
        ),
        if (cur.categories.isNotEmpty)
          pad(
            OvCard(
              key: const Key('insights-breakdown'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'SPENDING BREAKDOWN',
                    style: OvType.label(c.textPrimary, size: 12),
                  ),
                  Text(
                    'Current monthly cost by category',
                    style: OvType.mono(c.textSecondary, size: 12),
                  ),
                  const SizedBox(height: OvSpace.lg),
                  Wrap(
                    spacing: OvSpace.xl,
                    runSpacing: OvSpace.lg,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OvDonut(
                        values: [
                          for (final s in cur.categories) s.monthlyMinor,
                        ],
                        centerTop: format(cur.runRateMonthly),
                        centerBottom: '/ month',
                        semanticLabel:
                            'Monthly cost by category: ${[for (final s in cur.categories) '${s.category.label} ${s.percent}% ${format(Money(s.monthlyMinor, cur.currency))}'].join(', ')}',
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Column(
                          children: [
                            for (var i = 0; i < cur.categories.length; i++)
                              _LegendRow(
                                index: i,
                                label: cur.categories[i].category.label,
                                percent: cur.categories[i].percent,
                                amount: format(
                                  Money(
                                    cur.categories[i].monthlyMinor,
                                    cur.currency,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        pad(
          OvCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'SPENDING TREND',
                  style: OvType.label(c.textPrimary, size: 12),
                ),
                const SizedBox(height: OvSpace.md),
                OvTrendLine(
                  values: series,
                  labels: cur.series.map((e) => e.$1.short()).toList(),
                  lastLabel: format(Money(series.last, cur.currency)),
                  semanticLabel:
                      'Spending trend, latest ${format(Money(series.last, cur.currency))}',
                ),
              ],
            ),
          ),
        ),
        if (cur.top.isNotEmpty) ...[
          const OvSectionLabel('Top subscriptions'),
          for (final t in cur.top.take(5))
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpace.gutter,
                0,
                OvSpace.gutter,
                OvSpace.sm,
              ),
              child: OvCard(
                onTap: () => context.push(SubRoutes.detail(t.subscription.id)),
                semanticLabel:
                    '${t.subscription.serviceName}, ${format(Money(t.monthlyMinor, cur.currency))} per month, ${t.percent}%',
                child: ExcludeSemantics(
                  child: _TopRow(
                    name: t.subscription.serviceName,
                    amount: format(Money(t.monthlyMinor, cur.currency)),
                    percent: t.percent,
                  ),
                ),
              ),
            ),
        ],
        if (x.upcoming.isNotEmpty) ...[
          const OvSectionLabel('Upcoming payments · 30 days'),
          pad(
            OvGroup(
              children: [
                for (final (s, date) in x.upcoming.take(6))
                  OvRow(
                    icon: Icons.event_outlined,
                    title: s.serviceName,
                    subtitle: '${date.display()} · ${format(s.price)}',
                    onTap: () => context.push(SubRoutes.detail(s.id)),
                  ),
              ],
            ),
          ),
        ],
        if (x.priceChanges.isNotEmpty) ...[
          const OvSectionLabel('Price changes'),
          pad(
            OvGroup(
              children: [
                for (final p in x.priceChanges.take(6))
                  OvRow(
                    icon: p.change.isIncrease
                        ? Icons.trending_up
                        : Icons.trending_down,
                    title: p.subscription.serviceName,
                    subtitle:
                        '${format(Money(p.change.previousMinor, p.change.currency))} → '
                        '${format(Money(p.change.newMinor, p.change.currency))}',
                    onTap: () =>
                        context.push(SubRoutes.detail(p.subscription.id)),
                  ),
              ],
            ),
          ),
        ],
        if (x.trialConversions.isNotEmpty ||
            x.newInPeriod.isNotEmpty ||
            x.cancelledInPeriod.isNotEmpty)
          pad(
            Text(
              '${x.newInPeriod.length} new · ${x.cancelledInPeriod.length} cancelled · '
              '${x.trialConversions.length} trials converted in this period',
              style: OvType.mono(c.textSecondary, size: 12.5),
            ),
          ),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.index,
    required this.label,
    required this.percent,
    required this.amount,
  });
  final int index;
  final String label;
  final int percent;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: OvDonut.tone(c, index),
              shape: BoxShape.circle,
              border: index.isOdd ? Border.all(color: c.textPrimary) : null,
            ),
          ),
          const SizedBox(width: OvSpace.sm),
          // Label and figures wrap instead of overflowing at large text sizes.
          Expanded(
            child: Wrap(
              spacing: OvSpace.md,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: TextStyle(color: c.textPrimary, fontSize: 13.5),
                ),
                Text(
                  '$percent%  $amount',
                  style: OvType.mono(c.textSecondary, size: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One "Top subscriptions" row. The amount sits at the end of the row when
/// it fits comfortably; large amounts or large text move it onto its own
/// line under the bar, so nothing overflows or is clipped.
class _TopRow extends StatelessWidget {
  const _TopRow({
    required this.name,
    required this.amount,
    required this.percent,
  });

  final String name;
  final String amount;
  final int percent;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final amountStyle = OvType.mono(c.textPrimary, size: 13.5);
    final percentStyle = OvType.mono(c.textSecondary, size: 12);
    final bar = ClipRRect(
      borderRadius: OvRadius.pillAll,
      child: LinearProgressIndicator(
        value: percent / 100,
        minHeight: 4,
        color: c.textPrimary,
        backgroundColor: c.surfaceAlt,
      ),
    );
    final title = Text(name, style: Theme.of(context).textTheme.titleSmall);
    return LayoutBuilder(
      builder: (context, constraints) {
        const monogram = 44.0 + OvSpace.md;
        final side = measureTextWidth(context, amount, amountStyle);
        final stacked = side > (constraints.maxWidth - monogram) * 0.4;
        return Row(
          children: [
            OvMonogram(text: name, size: 44),
            const SizedBox(width: OvSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  const SizedBox(height: OvSpace.xs),
                  bar,
                  if (stacked) ...[
                    const SizedBox(height: OvSpace.xs),
                    Wrap(
                      key: const Key('top-row-stacked'),
                      spacing: OvSpace.md,
                      children: [
                        Text(amount, style: amountStyle),
                        Text('$percent%', style: percentStyle),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (!stacked) ...[
              const SizedBox(width: OvSpace.md),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(amount, style: amountStyle),
                  Text('$percent%', style: percentStyle),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
