import '../../../core/utils/local_date.dart';
import '../../subscriptions/domain/subscription.dart';
import '../../subscriptions/domain/subscription_event.dart';
import 'insights.dart';

/// A monthly report. Built from the same [Insights] calculation as the
/// Insights screen (as of the month's last day), so figures match the
/// ledger exactly.
class MonthlyReport {
  const MonthlyReport({
    required this.month,
    required this.generatedOn,
    required this.insights,
    required this.activeSubscriptions,
  });

  final YearMonth month;
  final LocalDate generatedOn;
  final Insights insights;

  /// Subscriptions active or in trial at the end of the month.
  final List<Subscription> activeSubscriptions;

  static MonthlyReport build(
    List<Subscription> all,
    YearMonth month, {
    required LocalDate generatedOn,
    required String preferredCurrency,
    Map<String, List<SubscriptionEvent>> events = const {},
  }) {
    final insights = Insights.compute(
      all,
      month.last,
      InsightRange.month,
      preferredCurrency: preferredCurrency,
      events: events,
    );
    final active =
        all
            .where(
              (s) =>
                  !s.archived &&
                  s.status.isBilling &&
                  !s.startDate.isAfter(month.last),
            )
            .toList()
          ..sort(
            (a, b) => a.serviceName.toLowerCase().compareTo(
              b.serviceName.toLowerCase(),
            ),
          );
    return MonthlyReport(
      month: month,
      generatedOn: generatedOn,
      insights: insights,
      activeSubscriptions: active,
    );
  }

  /// File name for sharing.
  String get fileName =>
      'OneVault-report-${month.year}-${month.month.toString().padLeft(2, '0')}.pdf';
}
