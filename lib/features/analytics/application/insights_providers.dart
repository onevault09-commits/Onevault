import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../authentication/application/auth_providers.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../../subscriptions/domain/subscription_event.dart';
import '../domain/insights.dart';

class InsightRangeController extends Notifier<InsightRange> {
  @override
  InsightRange build() {
    ref.watch(currentUidProvider); // reset for each account
    return InsightRange.months6;
  }

  void set(InsightRange r) => state = r;
}

final insightRangeProvider =
    NotifierProvider<InsightRangeController, InsightRange>(
      InsightRangeController.new,
    );

/// Currency the user chose to view (null = primary).
class InsightCurrencyController extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(currentUidProvider);
    return null;
  }

  void set(String? c) => state = c;
}

final insightCurrencyProvider =
    NotifierProvider<InsightCurrencyController, String?>(
      InsightCurrencyController.new,
    );

/// History events for every subscription (for price changes and trial
/// conversions). Reloaded when the ledger changes.
final ledgerEventsProvider =
    FutureProvider<Map<String, List<SubscriptionEvent>>>((ref) async {
      final uid = ref.watch(currentUidProvider);
      final subs = ref.watch(subscriptionsProvider).value ?? const [];
      if (uid == null || subs.isEmpty) return const {};
      final repo = ref.watch(subscriptionRepositoryProvider);
      final out = <String, List<SubscriptionEvent>>{};
      for (final s in subs) {
        try {
          out[s.id] = await repo.loadEvents(uid, s.id);
        } catch (_) {
          out[s.id] = const []; // offline: insights still work without history
        }
      }
      return out;
    });

final insightsProvider = Provider<AsyncValue<Insights>>((ref) {
  final subs = ref.watch(subscriptionsProvider);
  final events = ref.watch(ledgerEventsProvider).value ?? const {};
  final today = ref.watch(todayProvider);
  final range = ref.watch(insightRangeProvider);
  final currency = ref.watch(preferredCurrencyProvider);
  return subs.whenData(
    (list) => Insights.compute(
      list,
      today,
      range,
      preferredCurrency: currency,
      events: events,
    ),
  );
});
