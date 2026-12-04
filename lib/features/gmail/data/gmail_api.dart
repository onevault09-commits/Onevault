import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/utils/local_date.dart';
import '../domain/gmail_models.dart';

/// Outcome of asking Google to revoke access.
enum RevokeResult {
  /// Google confirmed the grant was revoked (HTTP 200).
  revoked,

  /// Google rejected the token (expired/invalid); revocation unconfirmed.
  rejected,

  /// Network or server error; revocation unconfirmed.
  failed,
}

enum GmailFailure {
  /// Access token expired or revoked (HTTP 401).
  unauthorized,

  /// The read-only scope was not granted.
  missingScope,

  /// Gmail API is not enabled for the app's Google Cloud project.
  apiDisabled,
  rateLimited,
  network,
  unknown,
}

class GmailApiException implements Exception {
  const GmailApiException(this.failure, [this.detail]);
  final GmailFailure failure;
  final String? detail;

  @override
  String toString() => 'GmailApiException(${failure.name}) $detail';
}

/// Minimal Gmail REST client (read-only endpoints only).
class GmailApiClient {
  GmailApiClient(this._http, {required this.accessToken});

  final http.Client _http;
  final String accessToken;

  static const _base = 'https://gmail.googleapis.com/gmail/v1/users/me';
  static const maxBodyChars = 20000;

  Future<Map<String, Object?>> _get(
    String path, [
    Map<String, String>? query,
  ]) async {
    final uri = Uri.parse('$_base$path').replace(queryParameters: query);
    http.Response res;
    try {
      res = await _http
          .get(uri, headers: {'Authorization': 'Bearer $accessToken'})
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw GmailApiException(GmailFailure.network, '$e');
    }
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, Object?>;
    }
    final body = res.body;
    switch (res.statusCode) {
      case 401:
        throw const GmailApiException(GmailFailure.unauthorized);
      case 403:
        if (body.contains('insufficientPermissions') ||
            body.contains('ACCESS_TOKEN_SCOPE_INSUFFICIENT')) {
          throw const GmailApiException(GmailFailure.missingScope);
        }
        if (body.contains('accessNotConfigured') ||
            body.contains('SERVICE_DISABLED')) {
          throw const GmailApiException(GmailFailure.apiDisabled);
        }
        if (body.contains('rateLimitExceeded') ||
            body.contains('userRateLimitExceeded')) {
          throw const GmailApiException(GmailFailure.rateLimited);
        }
        throw const GmailApiException(GmailFailure.unknown, 'HTTP 403');
      case 429:
        throw const GmailApiException(GmailFailure.rateLimited);
      default:
        throw GmailApiException(GmailFailure.unknown, 'HTTP ${res.statusCode}');
    }
  }

  /// Address of the authorized mailbox.
  Future<String?> profileEmail() async =>
      (await _get('/profile'))['emailAddress'] as String?;

  /// Message ids matching [query], newest first, up to [max].
  Future<List<String>> search(String query, {int max = 60}) async {
    final ids = <String>[];
    String? page;
    do {
      final res = await _get('/messages', {
        'q': query,
        'maxResults': '${max - ids.length < 50 ? max - ids.length : 50}',
        'pageToken': ?page,
      });
      final messages = (res['messages'] as List<Object?>?) ?? const [];
      ids.addAll(
        messages.map((m) => (m! as Map<String, Object?>)['id']! as String),
      );
      page = res['nextPageToken'] as String?;
    } while (page != null && ids.length < max);
    // Never exceed the cap, even if the server returns more than requested.
    return ids.length > max ? ids.sublist(0, max) : ids;
  }

  /// Fetches one message and reduces it to plain text in memory.
  Future<GmailMessage> message(String id) async {
    final res = await _get('/messages/$id', {'format': 'full'});
    return parseMessage(res);
  }

  /// Converts a Gmail API message resource into a [GmailMessage].
  static GmailMessage parseMessage(Map<String, Object?> res) {
    final payload = (res['payload'] as Map<String, Object?>?) ?? const {};
    final headers = <String, String>{
      for (final h in (payload['headers'] as List<Object?>?) ?? const [])
        ((h! as Map<String, Object?>)['name']! as String).toLowerCase():
            (h as Map<String, Object?>)['value']! as String,
    };
    final from = headers['from'] ?? '';
    final nameMatch = RegExp(r'^\s*"?([^"<]+?)"?\s*<').firstMatch(from);
    final emailMatch = RegExp(r'[\w.+-]+@([\w-]+(?:\.[\w-]+)+)')
        .firstMatch(from);
    final internal = int.tryParse('${res['internalDate'] ?? ''}');
    final plain = StringBuffer();
    final html = StringBuffer();
    void walk(Map<String, Object?> part) {
      final mime = part['mimeType'] as String? ?? '';
      final data = (part['body'] as Map<String, Object?>?)?['data'] as String?;
      if (data != null && (mime == 'text/plain' || mime == 'text/html')) {
        final decoded = _decode(data);
        (mime == 'text/plain' ? plain : html).writeln(decoded);
      }
      for (final p in (part['parts'] as List<Object?>?) ?? const []) {
        walk(p! as Map<String, Object?>);
      }
    }

    walk(payload);
    var text = plain.isNotEmpty ? plain.toString() : stripHtml(html.toString());
    if (text.trim().isEmpty) text = (res['snippet'] as String?) ?? '';
    if (text.length > maxBodyChars) text = text.substring(0, maxBodyChars);
    return GmailMessage(
      id: res['id']! as String,
      senderName: nameMatch?.group(1)?.trim(),
      senderDomain: emailMatch?.group(1)?.toLowerCase(),
      subject: headers['subject'] ?? '',
      date: internal == null
          ? null
          : LocalDate.fromDateTime(
              DateTime.fromMillisecondsSinceEpoch(internal),
            ),
      text: text,
    );
  }

  static String _decode(String b64url) {
    try {
      return utf8.decode(
        base64Url.decode(base64Url.normalize(b64url)),
        allowMalformed: true,
      );
    } catch (_) {
      return '';
    }
  }

  /// Rough HTML to text: drops scripts/styles, turns block tags into lines.
  static String stripHtml(String html) => html
      .replaceAll(
        RegExp(r'<(script|style)[^>]*>[\s\S]*?</\1>', caseSensitive: false),
        ' ',
      )
      .replaceAll(
        RegExp(r'<br\s*/?>|</(p|div|tr|li|h\d|table)>', caseSensitive: false),
        '\n',
      )
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&#36;', r'$')
      .replaceAll('&pound;', '£')
      .replaceAll('&euro;', '€')
      .replaceAll(RegExp(r'&#?\w+;'), ' ')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n\s*\n+'), '\n');

  /// Revokes the grant at Google. Only HTTP 200 confirms revocation; a 400
  /// (`invalid_token`) means the token was expired or already invalid, which
  /// does not prove the underlying grant is gone.
  static Future<RevokeResult> revoke(http.Client client, String token) async {
    try {
      final res = await client
          .post(
            Uri.parse('https://oauth2.googleapis.com/revoke'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {'token': token},
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) return RevokeResult.revoked;
      if (res.statusCode == 400) return RevokeResult.rejected;
      return RevokeResult.failed;
    } catch (_) {
      return RevokeResult.failed;
    }
  }
}
