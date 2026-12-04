import '../../../core/utils/local_date.dart';
import 'billing.dart';
import 'subscription.dart';

/// What the UI should say about a subscription's next payment. One pure
/// decision shared by list rows and the detail screen, so countdowns are
/// never shown for records that will not charge.
sealed class RenewalInfo {
  const RenewalInfo();

  /// Days at or below which a charge is highlighted as urgent.
  static const urgentDays = 3;

  static RenewalInfo of(Subscription s, LocalDate today) {
    if (s.status == SubscriptionStatus.cancelled) {
      return RenewalStopped(StopReason.cancelled, s.cancelledOn);
    }
    if (s.status == SubscriptionStatus.paused) {
      return RenewalStopped(StopReason.paused, s.pausedOn);
    }
    if (s.archived) return const RenewalStopped(StopReason.archived, null);
    // A trial whose end has passed is not rolled forward to a future cycle:
    // OneVault does not know whether it converted, so it asks the user.
    if (Billing.trialNeedsReview(s, today)) {
      return TrialAwaitingConfirmation(
        trialEnded: s.trialEndDate!,
        firstCharge: s.firstBillingDate,
      );
    }
    final next = Billing.nextCharge(s, today)!;
    return UpcomingRenewal(
      date: next,
      daysLeft: today.daysUntil(next),
      isFirstCharge: s.isTrial,
    );
  }
}

class UpcomingRenewal extends RenewalInfo {
  const UpcomingRenewal({
    required this.date,
    required this.daysLeft,
    required this.isFirstCharge,
  });

  final LocalDate date;

  /// Never negative: active renewals roll forward to today or later.
  final int daysLeft;

  /// True for a trial's first paid charge (rather than a renewal).
  final bool isFirstCharge;

  bool get isUrgent => daysLeft <= RenewalInfo.urgentDays;

  String get dateLabel => isFirstCharge ? 'First charge' : 'Next renewal';

  /// "Today" or the number of days, for the detail "Days left" row.
  String get daysValue => daysLeft == 0 ? 'Today' : '$daysLeft';

  /// Compact list-row text.
  String get shortLabel => switch (daysLeft) {
    0 => isFirstCharge ? 'Charges today' : 'Renews today',
    1 => '1 day left',
    _ => '$daysLeft days left',
  };
}

class TrialAwaitingConfirmation extends RenewalInfo {
  const TrialAwaitingConfirmation({
    required this.trialEnded,
    required this.firstCharge,
  });

  final LocalDate trialEnded;
  final LocalDate firstCharge;
}

enum StopReason { paused, cancelled, archived }

class RenewalStopped extends RenewalInfo {
  const RenewalStopped(this.reason, this.since);

  final StopReason reason;
  final LocalDate? since;

  String get label => switch (reason) {
    StopReason.paused => 'Paused',
    StopReason.cancelled => 'Cancelled',
    StopReason.archived => 'Archived',
  };

  String get explanation => switch (reason) {
    StopReason.paused => 'No charges expected while paused',
    StopReason.cancelled => 'No further charges expected',
    StopReason.archived => 'Not tracked while archived',
  };
}
