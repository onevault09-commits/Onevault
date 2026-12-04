import 'dart:convert';
import 'dart:io';

import 'package:onevault/core/config/app_config.dart';
import 'package:onevault/firebase_options.dart';

/// Helpers for the Firebase Auth emulator REST API (test-only).
class AuthEmulator {
  static String get _base =>
      'http://${AppConfig.emulatorHost}:${AppConfig.authEmulatorPort}';
  static String get _project =>
      DefaultFirebaseOptions.currentPlatform.projectId;

  static Future<Object?> _request(String method, String path) async {
    final client = HttpClient();
    try {
      final req = await client.openUrl(method, Uri.parse('$_base$path'));
      final res = await req.close();
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode >= 400) {
        throw HttpException(
          'Auth emulator $method $path -> ${res.statusCode}: $body',
        );
      }
      return body.isEmpty ? null : jsonDecode(body);
    } finally {
      client.close();
    }
  }

  /// Deletes every account in the emulator.
  static Future<void> clearAccounts() =>
      _request('DELETE', '/emulator/v1/projects/$_project/accounts');

  /// Follows the latest email-verification link sent to [email].
  static Future<void> verifyEmail(String email) async {
    final data = await _request(
      'GET',
      '/emulator/v1/projects/$_project/oobCodes',
    ) as Map<String, Object?>;
    final codes = (data['oobCodes'] as List<Object?>)
        .cast<Map<String, Object?>>()
        .where((c) => c['email'] == email && c['requestType'] == 'VERIFY_EMAIL')
        .toList();
    if (codes.isEmpty) throw StateError('No verification email for $email');
    final link = Uri.parse(codes.last['oobLink']! as String);
    final client = HttpClient();
    try {
      final req = await client.getUrl(
        link.replace(host: AppConfig.emulatorHost),
      );
      await (await req.close()).drain<void>();
    } finally {
      client.close();
    }
  }

  /// Number of password-reset emails recorded for [email].
  static Future<int> resetEmailCount(String email) async {
    final data = await _request(
      'GET',
      '/emulator/v1/projects/$_project/oobCodes',
    ) as Map<String, Object?>;
    return (data['oobCodes'] as List<Object?>)
        .cast<Map<String, Object?>>()
        .where(
          (c) => c['email'] == email && c['requestType'] == 'PASSWORD_RESET',
        )
        .length;
  }
}

/// Firestore emulator helper (bypasses rules with the owner token).
class FirestoreEmulator {
  static Future<void> clear() async {
    final project = DefaultFirebaseOptions.currentPlatform.projectId;
    final client = HttpClient();
    try {
      final req = await client.openUrl(
        'DELETE',
        Uri.parse(
          'http://${AppConfig.emulatorHost}:${AppConfig.firestoreEmulatorPort}'
          '/emulator/v1/projects/$project/databases/(default)/documents',
        ),
      );
      await (await req.close()).drain<void>();
    } finally {
      client.close();
    }
  }
}

/// Seeds a document with rules bypassed (emulator admin token). Test-only.
Future<void> seedDocumentAsAdmin(
  String path,
  Map<String, String> strings,
) async {
  final project = DefaultFirebaseOptions.currentPlatform.projectId;
  final client = HttpClient();
  try {
    final req = await client.openUrl(
      'PATCH',
      Uri.parse(
        'http://${AppConfig.emulatorHost}:${AppConfig.firestoreEmulatorPort}'
        '/v1/projects/$project/databases/(default)/documents/$path',
      ),
    );
    req.headers.set('Authorization', 'Bearer owner');
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({
        'fields': {
          for (final e in strings.entries) e.key: {'stringValue': e.value},
        },
      }),
    );
    final res = await req.close();
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode >= 400) {
      throw HttpException('Seeding $path failed: ${res.statusCode} $body');
    }
  } finally {
    client.close();
  }
}

/// Seeds a document from raw Firestore REST values (e.g.
/// `{'v': {'integerValue': '1'}}`), rules bypassed. Test-only: used to
/// recreate data written by an older, incompatible build.
Future<void> seedRawDocumentAsAdmin(
  String path,
  Map<String, Map<String, Object>> fields,
) async {
  final project = DefaultFirebaseOptions.currentPlatform.projectId;
  final client = HttpClient();
  try {
    final req = await client.openUrl(
      'PATCH',
      Uri.parse(
        'http://${AppConfig.emulatorHost}:${AppConfig.firestoreEmulatorPort}'
        '/v1/projects/$project/databases/(default)/documents/$path',
      ),
    );
    req.headers.set('Authorization', 'Bearer owner');
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'fields': fields}));
    final res = await req.close();
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode >= 400) {
      throw HttpException('Seeding $path failed: ${res.statusCode} $body');
    }
  } finally {
    client.close();
  }
}

/// Paths of every document under `users/{uid}` (rules bypassed, test-only).
Future<List<String>> listUserDocumentsAsAdmin(String uid) async {
  final project = DefaultFirebaseOptions.currentPlatform.projectId;
  final base =
      'http://${AppConfig.emulatorHost}:${AppConfig.firestoreEmulatorPort}'
      '/v1/projects/$project/databases/(default)/documents';
  final client = HttpClient();
  final found = <String>[];
  Future<Object?> call(String method, String url, [Object? body]) async {
    final req = await client.openUrl(method, Uri.parse(url));
    req.headers.set('Authorization', 'Bearer owner');
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    return text.isEmpty ? null : jsonDecode(text);
  }

  try {
    // Collection-group style scan: every collection id we use, any depth.
    for (final collection in ['subscriptions', 'events', 'receipts']) {
      final res = await call('POST', '$base:runQuery', {
        'structuredQuery': {
          'from': [
            {'collectionId': collection, 'allDescendants': true},
          ],
        },
      });
      for (final row in (res as List<Object?>? ?? const [])) {
        final doc =
            (row! as Map<String, Object?>)['document'] as Map<String, Object?>?;
        final name = doc?['name'] as String?;
        if (name != null && name.contains('/documents/users/$uid/')) {
          found.add(name);
        }
      }
    }
    final profile = await call('GET', '$base/users/$uid');
    if (profile is Map && profile['name'] != null) {
      found.add(profile['name']! as String);
    }
  } finally {
    client.close();
  }
  return found;
}

/// Whether the Auth emulator still has an account for [uid].
Future<bool> authAccountExists(String uid) async {
  final project = DefaultFirebaseOptions.currentPlatform.projectId;
  final client = HttpClient();
  try {
    final req = await client.postUrl(
      Uri.parse(
        'http://${AppConfig.emulatorHost}:${AppConfig.authEmulatorPort}'
        '/identitytoolkit.googleapis.com/v1/projects/$project/accounts:lookup',
      ),
    );
    req.headers.set('Authorization', 'Bearer owner');
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({
        'localId': [uid],
      }),
    );
    final res = await req.close();
    final body = jsonDecode(
      await res.transform(utf8.decoder).join(),
    ) as Map<String, Object?>;
    return (body['users'] as List<Object?>?)?.isNotEmpty ?? false;
  } finally {
    client.close();
  }
}
