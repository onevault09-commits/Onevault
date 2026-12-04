import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Converts Firestore [Timestamp] values to [DateTime] (shallow).
Map<String, Object?> decodeTimestamps(Map<String, Object?> data) => {
  for (final e in data.entries)
    e.key: e.value is Timestamp ? (e.value! as Timestamp).toDate() : e.value,
};

/// Firestore resolves write futures only after the server acknowledges them,
/// which never happens while offline even though the write is already
/// applied to the local cache and queued. This waits briefly and then
/// treats the write as queued, so the UI does not hang offline. Rule
/// rejections that arrive later are surfaced by the snapshot listeners.
///
/// Returns true when the server confirmed, false when queued offline.
Future<bool> commitWrite(
  Future<void> write, {
  Duration wait = const Duration(seconds: 6),
}) async {
  try {
    await write.timeout(wait);
    return true;
  } on TimeoutException {
    unawaited(write.catchError((Object _) {}));
    return false;
  }
}
