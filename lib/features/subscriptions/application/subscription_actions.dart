import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../authentication/application/auth_providers.dart';
import '../data/subscription_repository.dart';
import '../domain/detection.dart';
import '../domain/subscription.dart';
import 'ledger_providers.dart';

/// Ledger use cases. Every mutation goes through the repository, which
/// writes the matching history events in the same batch.
class SubscriptionActions {
  SubscriptionActions(this._ref);

  final Ref _ref;

  String get _uid {
    final uid = _ref.read(currentUidProvider);
    if (uid == null) {
      throw const AppException(
        AppErrorCode.permissionDenied,
        'You are signed out.',
      );
    }
    return uid;
  }

  SubscriptionRepository get _repo => _ref.read(subscriptionRepositoryProvider);

  /// Possible duplicates of [candidate] in the current ledger.
  List<DuplicateMatch> duplicatesOf(Subscription candidate) =>
      findPossibleDuplicates(
        candidate,
        _ref.read(subscriptionsProvider).value ?? const [],
      );

  Future<(String, WriteResult)> create(Subscription s) => _repo.create(_uid, s);

  Future<WriteResult?> update(Subscription before, Subscription after) =>
      _repo.update(_uid, before, after);

  Future<WriteResult?> pause(Subscription s) => update(
    s,
    s.copyWith(
      status: SubscriptionStatus.paused,
      pausedOn: () => _ref.read(todayProvider),
    ),
  );

  Future<WriteResult?> resume(Subscription s) => update(
    s,
    s.copyWith(status: SubscriptionStatus.active, pausedOn: () => null),
  );

  /// Records that the user cancelled with the provider. OneVault never
  /// cancels anything itself.
  Future<WriteResult?> markCancelled(Subscription s) => update(
    s,
    s.copyWith(
      status: SubscriptionStatus.cancelled,
      cancelledOn: () => _ref.read(todayProvider),
      pausedOn: () => null,
    ),
  );

  Future<WriteResult?> reactivate(Subscription s) => update(
    s,
    s.copyWith(
      status: SubscriptionStatus.active,
      cancelledOn: () => null,
      archived: false,
    ),
  );

  /// Confirms that a free trial became a paid subscription.
  Future<WriteResult?> confirmTrialConverted(Subscription s) =>
      update(s, s.copyWith(status: SubscriptionStatus.active));

  Future<WriteResult?> setArchived(Subscription s, bool archived) =>
      update(s, s.copyWith(archived: archived));

  Future<void> delete(Subscription s) => _repo.delete(_uid, s.id);
}

final subscriptionActionsProvider = Provider<SubscriptionActions>(
  SubscriptionActions.new,
);
