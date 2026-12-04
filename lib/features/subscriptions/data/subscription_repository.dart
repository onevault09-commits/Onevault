import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/firestore_utils.dart';
import '../../../core/utils/logger.dart';
import '../domain/subscription.dart';
import '../domain/subscription_event.dart';

/// Result of a write: whether the server confirmed it, or it is queued
/// offline and will sync later.
enum WriteResult { synced, queuedOffline }

/// Single write path for `users/{uid}/subscriptions/*` and their history.
class SubscriptionRepository {
  SubscriptionRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _subs(String uid) =>
      _db.collection('users').doc(uid).collection('subscriptions');

  CollectionReference<Map<String, dynamic>> _events(String uid, String id) =>
      _subs(uid).doc(id).collection('events');

  /// Live ledger, including metadata about pending offline writes.
  Stream<List<Subscription>> watchAll(String uid) => _subs(uid).snapshots().map(
    (q) => q.docs
        .map(
          (d) => Subscription.fromFirestore(d.id, decodeTimestamps(d.data())),
        )
        .whereType<Subscription>()
        .toList(),
  );

  /// Number of stored records this version cannot read (e.g. written by an
  /// older, incompatible build). They are never modified or deleted here.
  Stream<int> watchUnreadableCount(String uid) => _subs(uid).snapshots().map(
    (q) => q.docs
        .where(
          (d) => !Subscription.isReadable(d.id, decodeTimestamps(d.data())),
        )
        .length,
  );

  Stream<List<SubscriptionEvent>> watchEvents(String uid, String id) =>
      _events(uid, id)
          .orderBy('at', descending: true)
          .snapshots()
          .map(
            (q) => q.docs
                .map(
                  (d) => SubscriptionEvent.fromFirestore(
                    d.id,
                    decodeTimestamps(d.data()),
                  ),
                )
                .toList(),
          );

  Future<List<SubscriptionEvent>> loadEvents(String uid, String id) async {
    final q = await _events(uid, id).get();
    return q.docs
        .map(
          (d) =>
              SubscriptionEvent.fromFirestore(d.id, decodeTimestamps(d.data())),
        )
        .toList();
  }

  /// Creates a subscription and its creation event atomically.
  Future<(String, WriteResult)> create(String uid, Subscription s) async {
    _validate(s);
    final ref = _subs(uid).doc();
    final batch = _db.batch()
      ..set(ref, {
        ...s.toFirestore(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      })
      ..set(_events(uid, ref.id).doc(), _event(creationEvent(s)));
    return (ref.id, await _commit(batch));
  }

  /// Saves edits and appends one event per meaningful change, atomically.
  /// Returns null when nothing changed.
  Future<WriteResult?> update(
    String uid,
    Subscription before,
    Subscription after,
  ) async {
    _validate(after);
    final events = diffEvents(before, after);
    if (events.isEmpty) return null;
    final ref = _subs(uid).doc(before.id);
    final batch = _db.batch()
      ..update(ref, {
        ...after.toFirestore(),
        // Source is immutable after creation (enforced by rules too).
        'source': before.source.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    for (final e in events) {
      batch.set(_events(uid, before.id).doc(), _event(e));
    }
    return _commit(batch);
  }

  /// Deletes a subscription and its history. Safe to retry: the record is
  /// first frozen with `pendingDeletion`, then events are removed, then the
  /// record. A partial failure leaves a frozen record that the next attempt
  /// (or account deletion) completes.
  Future<void> delete(String uid, String id) async {
    final ref = _subs(uid).doc(id);
    try {
      final snap = await ref.get();
      if (snap.exists && snap.data()?['pendingDeletion'] != true) {
        await ref.update({
          'pendingDeletion': true,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await _deleteEvents(uid, id);
      await ref.delete();
    } catch (e, st) {
      AppLog.error('ledger', 'delete failed', e, st);
      throw AppException.from(e);
    }
  }

  Future<void> _deleteEvents(String uid, String id) async {
    while (true) {
      final page = await _events(uid, id).limit(200).get();
      if (page.docs.isEmpty) return;
      final batch = _db.batch();
      for (final d in page.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }

  /// Deletes every subscription (with history) for account deletion,
  /// including records left frozen by an earlier interrupted attempt.
  Future<int> deleteAll(String uid) async {
    var count = 0;
    final all = await _subs(uid).get();
    for (final d in all.docs) {
      await delete(uid, d.id);
      count++;
    }
    return count;
  }

  Map<String, Object?> _event(SubscriptionEvent e) => {
    ...e.toFirestore(),
    'at': FieldValue.serverTimestamp(),
  };

  void _validate(Subscription s) {
    final errors = s.validate();
    if (errors.isNotEmpty) {
      throw AppException(AppErrorCode.validation, errors.first);
    }
  }

  Future<WriteResult> _commit(WriteBatch batch) async {
    try {
      final synced = await commitWrite(batch.commit());
      return synced ? WriteResult.synced : WriteResult.queuedOffline;
    } catch (e, st) {
      AppLog.error('ledger', 'write failed', e, st);
      throw AppException.from(e);
    }
  }
}
