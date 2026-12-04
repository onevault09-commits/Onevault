import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/currencies.dart';
import '../../../core/utils/local_date.dart';
import '../../../shared/providers.dart';
import '../../authentication/application/auth_providers.dart';
import '../../dashboard/domain/dashboard_summary.dart';
import '../data/subscription_repository.dart';
import '../domain/billing.dart';
import '../domain/detection.dart';
import '../domain/subscription.dart';
import '../domain/subscription_event.dart';

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>(
  (ref) => SubscriptionRepository(ref.watch(firestoreProvider)),
);

/// Today's date (re-evaluated when invalidated, e.g. on app resume).
final todayProvider = Provider<LocalDate>(
  (ref) => LocalDate.today(ref.watch(clockProvider)),
);

/// The whole ledger for the signed-in user.
final subscriptionsProvider = StreamProvider<List<Subscription>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(subscriptionRepositoryProvider).watchAll(uid);
}, retry: noAutomaticRetry);

/// Stored subscription records this version cannot read (shown as a notice
/// on Home so they never disappear silently).
final unreadableSubscriptionsProvider = StreamProvider<int>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(0);
  return ref.watch(subscriptionRepositoryProvider).watchUnreadableCount(uid);
}, retry: noAutomaticRetry);

final subscriptionByIdProvider = Provider.family<Subscription?, String>(
  (ref, id) => ref
      .watch(subscriptionsProvider)
      .value
      ?.where((s) => s.id == id)
      .firstOrNull,
);

final subscriptionEventsProvider =
    StreamProvider.family<List<SubscriptionEvent>, String>((ref, id) {
      final uid = ref.watch(currentUidProvider);
      if (uid == null) return Stream.value(const []);
      return ref.watch(subscriptionRepositoryProvider).watchEvents(uid, id);
    }, retry: noAutomaticRetry);

final preferredCurrencyProvider = Provider<String>(
  (ref) =>
      ref.watch(profileProvider).value?.currencyPreference ??
      Currencies.defaultCode,
);

final dashboardProvider = Provider<AsyncValue<DashboardSummary>>((ref) {
  final subs = ref.watch(subscriptionsProvider);
  final today = ref.watch(todayProvider);
  final currency = ref.watch(preferredCurrencyProvider);
  return subs.whenData(
    (list) =>
        DashboardSummary.compute(list, today, preferredCurrency: currency),
  );
});

enum LedgerSort {
  renewal('Next renewal'),
  amount('Highest price'),
  name('Name A–Z'),
  recent('Recently added');

  const LedgerSort(this.label);
  final String label;
}

/// Search, filter and sort state for the subscription list.
class LedgerFilter {
  const LedgerFilter({
    this.query = '',
    this.status,
    this.category,
    this.sort = LedgerSort.renewal,
  });

  final String query;
  final SubscriptionStatus? status;
  final SubscriptionCategory? category;
  final LedgerSort sort;

  bool get isFiltering =>
      query.isNotEmpty || status != null || category != null;

  LedgerFilter copyWith({
    String? query,
    SubscriptionStatus? Function()? status,
    SubscriptionCategory? Function()? category,
    LedgerSort? sort,
  }) => LedgerFilter(
    query: query ?? this.query,
    status: status != null ? status() : this.status,
    category: category != null ? category() : this.category,
    sort: sort ?? this.sort,
  );
}

class LedgerFilterController extends Notifier<LedgerFilter> {
  @override
  LedgerFilter build() {
    // A different user never inherits the previous user's search/filters.
    ref.watch(currentUidProvider);
    return const LedgerFilter();
  }

  void setQuery(String q) => state = state.copyWith(query: q);
  void setStatus(SubscriptionStatus? s) =>
      state = state.copyWith(status: () => s);
  void setCategory(SubscriptionCategory? c) =>
      state = state.copyWith(category: () => c);
  void setSort(LedgerSort s) => state = state.copyWith(sort: s);
  void reset() => state = const LedgerFilter();
}

final ledgerFilterProvider =
    NotifierProvider<LedgerFilterController, LedgerFilter>(
      LedgerFilterController.new,
    );

/// Pure filtering/sorting used by the list screen and tests.
List<Subscription> applyLedgerFilter(
  List<Subscription> subs,
  LedgerFilter f,
  LocalDate today,
) {
  final q = normalizeServiceName(f.query);
  final out = subs.where((s) {
    if (s.archived) return false;
    if (f.status != null && s.status != f.status) return false;
    if (f.category != null && s.category != f.category) return false;
    if (q.isNotEmpty &&
        !normalizeServiceName('${s.serviceName} ${s.plan} ${s.category.label}')
            .contains(q)) {
      return false;
    }
    return true;
  }).toList();
  int byName(Subscription a, Subscription b) =>
      a.serviceName.toLowerCase().compareTo(b.serviceName.toLowerCase());
  switch (f.sort) {
    case LedgerSort.renewal:
      out.sort((a, b) {
        final na = Billing.nextCharge(a, today);
        final nb = Billing.nextCharge(b, today);
        if (na == null && nb == null) return byName(a, b);
        if (na == null) return 1;
        if (nb == null) return -1;
        final c = na.compareTo(nb);
        return c != 0 ? c : byName(a, b);
      });
    case LedgerSort.amount:
      // Different currencies are compared within currency only; group by
      // currency first so values are never compared across currencies.
      out.sort((a, b) {
        final c = a.currency.compareTo(b.currency);
        return c != 0 ? c : b.amountMinor.compareTo(a.amountMinor);
      });
    case LedgerSort.name:
      out.sort(byName);
    case LedgerSort.recent:
      out.sort(
        (a, b) => (b.createdAt ?? DateTime(9999)).compareTo(
          a.createdAt ?? DateTime(9999),
        ),
      );
  }
  return out;
}

final filteredSubscriptionsProvider = Provider<AsyncValue<List<Subscription>>>((
  ref,
) {
  final f = ref.watch(ledgerFilterProvider);
  final today = ref.watch(todayProvider);
  return ref
      .watch(subscriptionsProvider)
      .whenData((list) => applyLedgerFilter(list, f, today));
});
