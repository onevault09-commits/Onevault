import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/gmail/application/gmail_controller.dart';
import 'package:onevault/features/gmail/data/gmail_api.dart';
import 'package:onevault/features/gmail/data/gmail_authorizer.dart';
import 'package:onevault/features/gmail/domain/gmail_models.dart';
import 'package:onevault/features/settings/data/local_settings.dart';
import 'package:onevault/features/subscriptions/application/ledger_providers.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:onevault/shared/providers.dart';

import '../domain/billing_test.dart' show sub;
import '../helpers/test_app.dart';

String b64(String s) => base64Url.encode(utf8.encode(s)).replaceAll('=', '');

Map<String, Object?> apiMessage(
  String id, {
  required String from,
  required String subject,
  required String body,
  bool html = false,
  DateTime? date,
}) => {
  'id': id,
  'snippet': body.substring(0, body.length < 40 ? body.length : 40),
  'internalDate': '${(date ?? DateTime(2026, 9, 6)).millisecondsSinceEpoch}',
  'payload': {
    'mimeType': 'multipart/alternative',
    'headers': [
      {'name': 'From', 'value': from},
      {'name': 'Subject', 'value': subject},
    ],
    'parts': [
      {
        'mimeType': html ? 'text/html' : 'text/plain',
        'body': {'data': b64(body)},
      },
    ],
  },
};

GmailMessage msg(
  String id,
  String from,
  String subject,
  String body, {
  DateTime? date,
}) => GmailApiClient.parseMessage(
  apiMessage(id, from: from, subject: subject, body: body, date: date),
);

/// Fake Gmail backend serving a fixed mailbox.
class FakeMailbox {
  FakeMailbox(this.messages, {this.email = 'me@gmail.com'});
  final List<Map<String, Object?>> messages;
  String email;
  int status = 200;
  String errorBody = '';
  final requests = <http.Request>[];
  final validTokens = <String>{'good'};

  http.Client client() => MockClient((req) async {
    requests.add(req);
    final token = req.headers['Authorization']?.replaceFirst('Bearer ', '');
    if (req.url.host == 'oauth2.googleapis.com') {
      validTokens.remove((req.bodyFields)['token']);
      return http.Response('', 200);
    }
    if (!validTokens.contains(token)) {
      return http.Response('{"error":"invalid"}', 401);
    }
    if (status != 200) return http.Response(errorBody, status);
    final path = req.url.path;
    if (path.endsWith('/profile')) {
      return http.Response(jsonEncode({'emailAddress': email}), 200);
    }
    if (path.endsWith('/messages')) {
      return http.Response(
        jsonEncode({
          'messages': [
            for (final m in messages) {'id': m['id']},
          ],
        }),
        200,
      );
    }
    final id = path.split('/').last;
    final m = messages.firstWhere((x) => x['id'] == id);
    return http.Response(jsonEncode(m), 200);
  });
}

class FakeAuthorizer implements GmailAuthorizer {
  GmailGrant? grant = const GmailGrant(
    email: 'me@gmail.com',
    accessToken: 'good',
  );
  GmailAuthException? connectError;
  String? silent = 'good';
  final cleared = <String>[];
  final disconnected = <String?>[];
  int connectCalls = 0;

  /// What Google answers to a revoke request.
  RevokeResult revokeResult = RevokeResult.revoked;

  /// Optional probe recording whether the user was still signed in when a
  /// silent token was requested (sign-out ordering).
  bool Function()? sessionAlive;
  final silentWhileSignedIn = <bool>[];

  @override
  Future<GmailGrant> connect() async {
    connectCalls++;
    if (connectError != null) throw connectError!;
    return grant!;
  }

  @override
  Future<String?> silentAccessToken(String email) async {
    if (sessionAlive != null) silentWhileSignedIn.add(sessionAlive!());
    return silent;
  }

  @override
  Future<void> clearToken(String token) async => cleared.add(token);

  @override
  Future<RevokeResult?> disconnect(String? token) async {
    disconnected.add(token);
    return token == null ? null : revokeResult;
  }
}

void main() {
  group('Gmail REST client', () {
    test('decodes plain text and HTML bodies and sender details', () {
      final m = msg(
        '1',
        '"Netflix" <info@mailer.netflix.com>',
        'Your receipt',
        'Total Rs 1,100',
      );
      expect(m.senderName, 'Netflix');
      expect(m.senderDomain, 'mailer.netflix.com');
      expect(m.text, contains('Total Rs 1,100'));
      final h = GmailApiClient.parseMessage(
        apiMessage(
          '2',
          from: 'Shop <a@shop.com>',
          subject: 'x',
          body: '<html><style>.a{}</style><p>Total&nbsp;Rs 500</p><br>Thanks</html>',
          html: true,
        ),
      );
      expect(h.text, contains('Total Rs 500'));
      expect(h.text, isNot(contains('<p>')));
      expect(h.text, isNot(contains('.a{}')));
    });

    test('maps HTTP failures to typed errors', () async {
      Future<GmailFailure> failureFor(int status, String body) async {
        final api = GmailApiClient(
          MockClient((_) async => http.Response(body, status)),
          accessToken: 't',
        );
        try {
          await api.search('q');
        } on GmailApiException catch (e) {
          return e.failure;
        }
        fail('no error');
      }

      expect(await failureFor(401, ''), GmailFailure.unauthorized);
      expect(
        await failureFor(403, '{"reason":"insufficientPermissions"}'),
        GmailFailure.missingScope,
      );
      expect(
        await failureFor(403, '{"reason":"accessNotConfigured"}'),
        GmailFailure.apiDisabled,
      );
      expect(await failureFor(429, ''), GmailFailure.rateLimited);
      expect(await failureFor(500, ''), GmailFailure.unknown);
    });

    test('search paginates and stops at the limit', () async {
      var calls = 0;
      final api = GmailApiClient(
        MockClient((req) async {
          calls++;
          final page = req.url.queryParameters['pageToken'];
          return http.Response(
            jsonEncode({
              'messages': [
                for (var i = 0; i < 50; i++) {'id': '${page ?? 'a'}$i'},
              ],
              'nextPageToken': page == null ? 'b' : 'c',
            }),
            200,
          );
        }),
        accessToken: 't',
      );
      final ids = await api.search('q', max: 60);
      expect(ids, hasLength(60));
      expect(calls, 2);
    });

    test('revoke is confirmed only by HTTP 200', () async {
      Future<RevokeResult> withStatus(int code) => GmailApiClient.revoke(
        MockClient((_) async => http.Response('', code)),
        't',
      );
      expect(await withStatus(200), RevokeResult.revoked);
      expect(await withStatus(400), RevokeResult.rejected);
      expect(await withStatus(503), RevokeResult.failed);
      expect(
        await GmailApiClient.revoke(
          MockClient((_) async => throw const SocketExceptionLike()),
          't',
        ),
        RevokeResult.failed,
      );
    });

    test('query covers 12 months of receipts, renewals and trials', () {
      final q = gmailSearchQuery();
      expect(q, startsWith('newer_than:12m'));
      for (final w in ['receipt', 'renewal', 'trial', 'subscription']) {
        expect(q, contains(w));
      }
    });

    test('only the read-only scope is defined', () {
      expect(
        gmailReadonlyScope,
        'https://www.googleapis.com/auth/gmail.readonly',
      );
    });

    test('source refs are stable and do not expose the message id', () {
      expect(gmailSourceRef('abc'), gmailSourceRef('abc'));
      expect(gmailSourceRef('abc'), isNot(contains('abc')));
      expect(gmailSourceRef('abc').length, lessThanOrEqualTo(128));
    });
  });

  group('review queue', () {
    final today = DateTime(2026, 9, 10);
    final messages = [
      msg(
        'n1',
        'Netflix <info@netflix.com>',
        'Your Netflix receipt',
        'Monthly membership\nTotal PKR 1,100\nDate 06 Sep 2026',
        date: today,
      ),
      msg(
        'n2',
        'Netflix <info@netflix.com>',
        'Your Netflix receipt',
        'Monthly membership\nTotal PKR 1,100\nDate 06 Aug 2026',
        date: DateTime(2026, 8, 6),
      ),
      msg(
        's1',
        'Spotify <no-reply@spotify.com>',
        'Your free trial',
        'Your free trial ends on 20 Sep 2026. Then PKR 349/month',
        date: today,
      ),
      msg(
        'u1',
        '"Acme Learning" <billing@acme.io>',
        'Subscription renewed',
        'Your subscription renewed. Amount paid USD 15.00 per month',
        date: today,
      ),
      msg(
        'x1',
        'Friend <f@example.com>',
        'Lunch?',
        'See you at 1pm',
        date: today,
      ),
      msg(
        'o1',
        'Store <s@store.com>',
        'Your order',
        'One-time purchase. Total Rs 2,000',
        date: today,
      ),
    ];

    test(
      'one candidate per merchant, newest email, ignoring non-subscriptions',
      () {
        final c = buildCandidates(
          messages,
          existing: const [],
          dismissed: const {},
          preferredCurrency: 'PKR',
        );
        expect(c.map((x) => x.merchant).toSet(), {
          'Netflix',
          'Spotify',
          'Acme Learning',
        });
        final netflix = c.firstWhere((x) => x.merchant == 'Netflix');
        expect(netflix.occurrences, 2);
        expect(netflix.sourceRef, gmailSourceRef('n1'));
        expect(netflix.messageDate, LocalDate(2026, 9, 10));
        final spotify = c.firstWhere((x) => x.merchant == 'Spotify');
        expect(spotify.extraction.isTrial, isTrue);
      },
    );

    test('unknown senders are kept with an uncertain merchant', () {
      final c = buildCandidates(
        messages,
        existing: const [],
        dismissed: const {},
        preferredCurrency: 'PKR',
      );
      final acme = c.firstWhere((x) => x.merchant == 'Acme Learning');
      expect(acme.extraction.merchant.isCertain, isFalse);
      expect(acme.extraction.currency.value, 'USD');
    });

    test('no matches yields an empty queue', () {
      expect(
        buildCandidates(
          [messages[4]],
          existing: const [],
          dismissed: const {},
          preferredCurrency: 'PKR',
        ),
        isEmpty,
      );
    });

    test('dismissed and already imported emails are skipped', () {
      final imported = sub(
        id: 'a',
      ).copyWith(serviceName: 'Spotify', sourceRef: () => gmailSourceRef('s1'));
      final c = buildCandidates(
        messages,
        existing: [imported],
        dismissed: {gmailSourceRef('n1'), gmailSourceRef('n2')},
        preferredCurrency: 'PKR',
      );
      expect(c.map((x) => x.merchant), ['Acme Learning']);
    });

    test(
      'services already in the ledger are flagged, price changes highlighted',
      () {
        final tracked = sub(
          id: 'net',
          amount: 110000,
        ).copyWith(serviceName: 'Netflix', serviceId: () => 'netflix');
        final cheaper = sub(
          id: 'spo',
          amount: 29900,
        ).copyWith(serviceName: 'Spotify', serviceId: () => 'spotify');
        final c = buildCandidates(
          messages,
          existing: [tracked, cheaper],
          dismissed: const {},
          preferredCurrency: 'PKR',
        );
        expect(
          c.firstWhere((x) => x.merchant == 'Netflix').status,
          CandidateStatus.alreadyTracked,
        );
        final s = c.firstWhere((x) => x.merchant == 'Spotify');
        expect(s.status, CandidateStatus.priceDiffers);
        expect(s.matchedSubscriptionId, 'spo');
      },
    );

    test('candidates hold no subject or body', () {
      final c = buildCandidates(
        messages,
        existing: const [],
        dismissed: const {},
        preferredCurrency: 'PKR',
      );
      for (final x in c) {
        expect(x.senderLabel, isNot(contains('receipt')));
        expect(x.merchant, isNot(contains('Total')));
      }
    });
  });

  group('GmailController', () {
    late FakeMailbox mailbox;
    late FakeAuthorizer auth;
    late ProviderContainer container;
    late LocalSettings local;

    /// A new container simulates an app restart; device settings persist.
    Future<void> setUpContainer({
      List<Subscription> existing = const [],
    }) async {
      container = ProviderContainer(
        overrides: [
          localSettingsProvider.overrideWithValue(local),
          gmailAuthorizerProvider.overrideWithValue(auth),
          httpClientProvider.overrideWithValue(mailbox.client()),
          subscriptionsProvider.overrideWith((ref) => Stream.value(existing)),
          clockProvider.overrideWithValue(() => DateTime(2026, 9, 10, 8)),
        ],
      );
      container.listen(subscriptionsProvider, (_, _) {});
      await container.read(subscriptionsProvider.future);
    }

    setUp(() async {
      local = await memoryLocalSettings();
      mailbox = FakeMailbox([
        apiMessage(
          'n1',
          from: 'Netflix <info@netflix.com>',
          subject: 'Receipt',
          body: 'Monthly membership\nTotal PKR 1,100',
        ),
      ]);
      auth = FakeAuthorizer();
      await setUpContainer();
    });
    tearDown(() => container.dispose());

    GmailController ctrl() => container.read(gmailControllerProvider.notifier);
    GmailState state() => container.read(gmailControllerProvider);

    test('starts disconnected and never touches Gmail before consent', () {
      expect(state().connection, GmailConnection.disconnected);
      expect(mailbox.requests, isEmpty);
    });

    /// A session whose ledger is not loaded when scanning starts (nobody
    /// listening yet, or still arriving).
    ProviderContainer lateLedger(Stream<List<Subscription>> Function() ledger) {
      final c = ProviderContainer(
        overrides: [
          localSettingsProvider.overrideWithValue(local),
          gmailAuthorizerProvider.overrideWithValue(auth),
          httpClientProvider.overrideWithValue(mailbox.client()),
          subscriptionsProvider.overrideWith((ref) => ledger()),
          clockProvider.overrideWithValue(() => DateTime(2026, 9, 10, 8)),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('duplicates are checked even when the ledger loads late', () async {
      final tracked = sub(
        id: 'net',
        amount: 110000,
      ).copyWith(serviceName: 'Netflix', serviceId: () => 'netflix');
      final c = lateLedger(
        () => Stream.fromFuture(
          Future.delayed(const Duration(milliseconds: 300), () => [tracked]),
        ),
      );
      final g = c.read(gmailControllerProvider.notifier);
      await g.connect();
      await g.scan();
      final st = c.read(gmailControllerProvider);
      expect(st.pending, isEmpty, reason: 'Netflix is already tracked');
      expect(st.candidates.single.status, CandidateStatus.alreadyTracked);
    });

    test('a scan stops when the ledger cannot be loaded', () async {
      final c = lateLedger(
        () => Stream<List<Subscription>>.error(StateError('ledger failed')),
      );
      final g = c.read(gmailControllerProvider.notifier);
      await g.connect();
      final before = mailbox.requests.length;
      await g.scan();
      final st = c.read(gmailControllerProvider);
      expect(st.candidates, isEmpty);
      expect(st.scanning, isFalse);
      expect(st.message, contains('duplicates'));
      expect(mailbox.requests.length, before, reason: 'Gmail not searched');
    });

    test('connect and scan builds the review queue', () async {
      expect(await ctrl().connect(), isTrue);
      expect(state().connection, GmailConnection.connected);
      expect(state().email, 'me@gmail.com');
      await ctrl().scan();
      expect(state().pending.single.merchant, 'Netflix');
      expect(state().lastScan, DateTime(2026, 9, 10, 8));
      // Only read-only GET requests were made.
      expect(mailbox.requests.every((r) => r.method == 'GET'), isTrue);
    });

    test('permission denied or cancelled leaves it disconnected', () async {
      auth.connectError = const GmailAuthException(GmailAuthFailure.cancelled);
      expect(await ctrl().connect(), isFalse);
      expect(state().connection, GmailConnection.disconnected);
      expect(state().message, contains('cancelled'));
      auth.connectError = const GmailAuthException(GmailAuthFailure.denied);
      await ctrl().connect();
      expect(state().message, contains('not granted'));
      auth.connectError = const GmailAuthException(
        GmailAuthFailure.notConfigured,
      );
      await ctrl().connect();
      expect(state().message, contains('not configured'));
    });

    test(
      'expired authorization with no silent token asks to reconnect',
      () async {
        await ctrl().connect();
        container.dispose();
        auth.silent = null;
        await setUpContainer(); // new session: no cached token
        expect(state().connection, GmailConnection.connected);
        await ctrl().scan();
        expect(state().connection, GmailConnection.needsReconnect);
        expect(state().message, contains('expired'));
      },
    );

    test('a rejected token is refreshed silently once', () async {
      await ctrl().connect();
      mailbox.validTokens
        ..clear()
        ..add('fresh');
      auth.silent = 'fresh';
      await ctrl().scan();
      expect(auth.cleared, ['good']);
      expect(state().connection, GmailConnection.connected);
      expect(state().pending, hasLength(1));
    });

    test(
      'revoked access (token rejected, no refresh) asks to reconnect',
      () async {
        await ctrl().connect();
        mailbox.validTokens.clear();
        auth.silent = null;
        await ctrl().scan();
        expect(state().connection, GmailConnection.needsReconnect);
        expect(state().message, contains('revoked'));
      },
    );

    test('missing scope and disabled API give clear messages', () async {
      await ctrl().connect();
      mailbox
        ..status = 403
        ..errorBody = '{"reason":"insufficientPermissions"}';
      await ctrl().scan();
      expect(state().connection, GmailConnection.needsReconnect);
      expect(state().message, contains('Read-only Gmail permission'));

      await ctrl().connect();
      mailbox.errorBody = '{"reason":"accessNotConfigured"}';
      await ctrl().scan();
      expect(state().message, contains('Gmail API is not enabled'));
    });

    test(
      'a different mailbox than the connected one requires reconnecting',
      () async {
        await ctrl().connect();
        mailbox.email = 'someone-else@gmail.com';
        auth.silent = null;
        await ctrl().scan();
        expect(state().connection, GmailConnection.needsReconnect);
      },
    );

    test('no matches reports clearly', () async {
      mailbox.messages.clear();
      await ctrl().connect();
      await ctrl().scan();
      expect(state().candidates, isEmpty);
      expect(state().message, contains('No new subscription emails'));
    });

    test('dismissed items stay dismissed on the next scan', () async {
      await ctrl().connect();
      await ctrl().scan();
      await ctrl().dismiss(state().pending.single);
      expect(state().pending, isEmpty);
      await ctrl().scan();
      expect(state().pending, isEmpty);
    });

    test('disconnect revokes and reports Google\'s confirmation', () async {
      await ctrl().connect();
      await ctrl().scan();
      expect(await ctrl().disconnect(), DisconnectOutcome.revoked);
      expect(auth.disconnected, ['good']);
      expect(state().connection, GmailConnection.disconnected);
      expect(state().email, isNull);
      expect(state().candidates, isEmpty);
      expect(state().message, contains('Google confirmed'));
      expect(
        container.read(localSettingsProvider).getString('gmailEmail'),
        isNull,
      );
    });

    test(
      'after a restart, disconnect revokes using silent authorization',
      () async {
        await ctrl().connect();
        container.dispose();
        await setUpContainer(); // no cached token in the new session
        expect(await ctrl().disconnect(), DisconnectOutcome.revoked);
        expect(auth.disconnected, ['good']);
      },
    );

    test('silent authorization failing is reported, not hidden', () async {
      await ctrl().connect();
      container.dispose();
      auth.silent = null; // e.g. Google account removed from the phone
      await setUpContainer();
      expect(await ctrl().disconnect(), DisconnectOutcome.notAttempted);
      expect(state().message, contains('could not get permission to revoke'));
      expect(state().message, isNot(contains('confirmed')));
      // Local state is still cleared.
      expect(state().email, isNull);
      expect(
        container.read(localSettingsProvider).getString('gmailEmail'),
        isNull,
      );
    });

    test(
      'a token Google rejects (already revoked/expired) is unconfirmed',
      () async {
        await ctrl().connect();
        auth.revokeResult = RevokeResult.rejected;
        expect(await ctrl().disconnect(), DisconnectOutcome.unconfirmed);
        expect(state().message, contains('did not confirm'));
        expect(state().message, contains('myaccount.google.com/permissions'));
      },
    );

    test('a network failure during revoke is unconfirmed', () async {
      await ctrl().connect();
      auth.revokeResult = RevokeResult.failed;
      expect(await ctrl().disconnect(), DisconnectOutcome.unconfirmed);
      expect(state().connection, GmailConnection.disconnected);
    });

    test(
      'revokeForSignOut does nothing when Gmail was never connected',
      () async {
        expect(await ctrl().revokeForSignOut(), isNull);
        expect(auth.disconnected, isEmpty);
      },
    );
  });
}

class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}
