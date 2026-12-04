import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/firestore_utils.dart';
import '../../subscriptions/data/subscription_repository.dart';
import '../domain/receipt.dart';

/// Receipt metadata in `users/{uid}/receipts`. Files are never uploaded.
class ReceiptRepository {
  ReceiptRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _db.collection('users').doc(uid).collection('receipts');

  Stream<List<Receipt>> watchAll(String uid) => _col(uid).snapshots().map(
    (q) =>
        q.docs
            .map((d) => Receipt.fromFirestore(d.id, decodeTimestamps(d.data())))
            .whereType<Receipt>()
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date)),
  );

  Future<(String, WriteResult)> create(String uid, Receipt r) async {
    final ref = _col(uid).doc();
    try {
      final synced = await commitWrite(
        ref.set({
          ...r.toFirestore(),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );
      return (ref.id, synced ? WriteResult.synced : WriteResult.queuedOffline);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> linkSubscription(
    String uid,
    String receiptId,
    String subscriptionId,
  ) async {
    try {
      await commitWrite(
        _col(uid).doc(receiptId).update({
          'subscriptionId': subscriptionId,
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> delete(String uid, String id) async {
    try {
      await _col(uid).doc(id).delete();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<int> deleteAll(String uid) async {
    final all = await _col(uid).get();
    for (final d in all.docs) {
      await d.reference.delete();
    }
    return all.docs.length;
  }
}
