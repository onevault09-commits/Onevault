import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/ov_theme.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/local_date.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/ov_surfaces.dart';
import '../../../../core/widgets/text_measure.dart';
import '../../domain/renewal_info.dart';
import '../../domain/subscription.dart';

/// Short renewal text for list rows, with its urgency.
(String, bool) renewalLabel(Subscription s, LocalDate today) =>
    switch (RenewalInfo.of(s, today)) {
      UpcomingRenewal(:final shortLabel, :final isUrgent) => (
        shortLabel,
        isUrgent,
      ),
      TrialAwaitingConfirmation() => ('Trial ended · confirm', true),
      RenewalStopped(:final label) => (label, false),
    };

/// Ledger row: monogram, service, plan, amount, renewal countdown, status.
class SubscriptionTile extends StatelessWidget {
  const SubscriptionTile({
    super.key,
    required this.subscription,
    required this.today,
    required this.onTap,
    this.compact = false,
  });

  final Subscription subscription;
  final LocalDate today;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    final s = subscription;
    final (label, urgent) = renewalLabel(s, today);
    final amount = format(s.price);
    final sub = [
      if (s.plan.isNotEmpty) s.plan,
      if (s.isTrial) 'Free trial',
      if (!compact && s.plan.isEmpty && !s.isTrial) s.interval.label,
    ].join(' · ');
    return OvCard(
      onTap: onTap,
      padding: EdgeInsets.symmetric(
        horizontal: OvSpace.lg,
        vertical: compact ? OvSpace.sm : OvSpace.md,
      ),
      semanticLabel:
          '${s.serviceName}${s.plan.isEmpty ? '' : ', ${s.plan}'}, $amount '
          'per ${s.interval.per}, ${s.status.label}${label.isEmpty ? '' : ', $label'}',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final monogram = compact ? 40.0 : 52.0;
            final amountStyle = OvType.mono(
              c.textPrimary,
              size: 15,
              weight: FontWeight.w500,
            );
            final labelStyle = OvType.mono(c.textSecondary, size: 12.5);
            final textWidth =
                constraints.maxWidth - monogram - OvSpace.lg - OvSpace.sm - 24;
            // The amount column takes only the width it needs. When it
            // would leave the name less than ~58% of the row (large
            // amounts or large text), amount and renewal move under the
            // name, so names are never squeezed or cut off.
            final trailing = [
              measureTextWidth(context, amount, amountStyle),
              if (label.isNotEmpty)
                measureTextWidth(context, label, labelStyle) +
                    (urgent ? 12 : 0),
            ].reduce((a, b) => a > b ? a : b);
            final stacked = trailing > textWidth * 0.42;
            final amountText = Text(
              amount,
              textAlign: stacked ? TextAlign.start : TextAlign.end,
              style: amountStyle,
            );
            final renewal = label.isEmpty
                ? null
                : OvUrgentText(
                    label,
                    key: const Key('tile-renewal'),
                    urgent: urgent,
                    align: stacked ? TextAlign.start : TextAlign.end,
                  );
            return Row(
              children: [
                OvMonogram(text: s.serviceName, size: monogram),
                const SizedBox(width: OvSpace.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.serviceName, style: t.titleMedium),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          style: OvType.mono(c.textSecondary, size: 12.5),
                        ),
                      if (stacked) ...[
                        const SizedBox(height: OvSpace.xs),
                        Wrap(
                          key: const Key('tile-stacked'),
                          spacing: OvSpace.md,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [amountText, ?renewal],
                        ),
                      ],
                    ],
                  ),
                ),
                if (!stacked) ...[
                  const SizedBox(width: OvSpace.sm),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [amountText, ?renewal],
                  ),
                ],
                Icon(Icons.chevron_right, color: c.textSecondary),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Count tile (5 ACTIVE ●).
class StatusCountTile extends StatelessWidget {
  const StatusCountTile({
    super.key,
    required this.count,
    required this.label,
    required this.glyph,
    this.onTap,
  });

  final int count;
  final String label;
  final Widget glyph;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return OvCard(
      onTap: onTap,
      padding: const EdgeInsets.all(OvSpace.lg),
      semanticLabel: '$count $label',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '$count',
                    style: OvType.displayFigure(c.textPrimary, size: 34),
                  ),
                ),
                glyph,
              ],
            ),
            const SizedBox(height: OvSpace.sm),
            // Never break a word mid-way ("CANCELLE / D"): one line, tighter
            // tracking, and shrink only this short label if still too wide.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                label.toUpperCase(),
                maxLines: 1,
                softWrap: false,
                style: OvType.label(
                  c.textSecondary,
                  size: 10.5,
                ).copyWith(letterSpacing: 1.2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
