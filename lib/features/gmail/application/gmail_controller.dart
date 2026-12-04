import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/utils/local_date.dart';
import '../../../core/utils/logger.dart';
import '../../../shared/providers.dart';
import '../../authentication/application/auth_providers.dart';
import '../../receipts/domain/receipt_parser.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../../subscriptions/domain/detection.dart';
import '../../subscriptions/domain/subscription.dart';
import '../data/gmail_api.dart';
import '../data/gmail_authorizer.dart';
import '../domain/gmail_models.dart';

enum GmailConnection { disconnected, connected, needsReconnect }

/// What disconnecting achieved. Only [revoked] means Google confirmed it.
enum DisconnectOutcome {
  revoked(
    'Gmail disconnected. Google confirmed OneVault’s access was revoked.',
  ),
  unconfirmed(
    'Gmail disconnected on this phone, but Google did not confirm the '
    'revocation. To be sure, remove OneVault at '
    'myaccount.google.com/permissions.',
  ),
  notAttempted(
    'Gmail disconnected on this phone. OneVault could not get permission to '
    'revoke access (it may already be revoked). To be sure, check '
    'myaccount.google.com/permissions.',
  );

  const DisconnectOutcome(this.message);
  final String message;
}

/// UI state for the Gmail feature. Device-local: nothing about the mailbox
/// is stored in Firestore.
class GmailState {
  const GmailState({
    this.connection = GmailConnection.disconnected,
    this.email,
    this.scanning = false,
    this.lastScan,
    this.candidates = const [],
    this.message,
    this.scannedCount = 0,
  });

  final GmailConnection connection;
  final String? email;
  final bool scanning;
  final DateTime? lastScan;
  final List<GmailCandidate> candidates;

  /// Latest status or problem in plain language.
  final String? message;
  final int scannedCount;

  bool get isConnected => connection == GmailConnection.connected;

  List<GmailCandidate> get pending => candidates
      .where((c) => c.status != CandidateStatus.alreadyTracked)
      .toList();

  GmailState copyWith({
    GmailConnection? connection,
    String? Function()? email,
    bool? scanning,
    DateTime? Function()? lastScan,
    List<GmailCandidate>? candidates,
    String? Function()? message,
    int? scannedCount,
  }) => GmailState(
    connection: connection ?? this.connection,
    email: email != null ? email() : this.email,
    scanning: scanning ?? this.scanning,
    lastScan: lastScan != null ? lastScan() : this.lastScan,
    candidates: candidates ?? this.candidates,
    message: message != null ? message() : this.message,
    scannedCount: scannedCount ?? this.scannedCount,
  );
}

final httpClientProvider = Provider<http.Client>((ref) {
  final c = http.Client();
  ref.onDispose(c.close);
  return c;
});

final gmailAuthorizerProvider = Provider<GmailAuthorizer>(
  (ref) => GoogleGmailAuthorizer(
    ref.watch(googleSignInProvider),
    (t) => GmailApiClient.revoke(ref.read(httpClientProvider), t),
  ),
);

/// Builds an API client for a token (overridable in tests).
final gmailApiFactoryProvider = Provider<GmailApiClient Function(String token)>(
  (ref) =>
      (token) =>
          GmailApiClient(ref.read(httpClientProvider), accessToken: token),
);

class GmailController extends Notifier<GmailState> {
  static const _emailKey = 'gmailEmail';
  static const _scanKey = 'gmailLastScan';
  static const _dismissedKey = 'gmailDismissed';
  String? _token;

  @override
  GmailState build() {
    // Forget the device's Gmail connection when the OneVault user signs out.
    // Safety net for any session end (sign-out, deleted or disabled account):
    // drop everything about this user's Gmail connection from memory and the
    // device. Revocation itself runs earlier, in [revokeForSignOut], while
    // silent authorization is still possible.
    ref.listen(sessionKeyProvider, (prev, next) {
      final prevUid = prev?.value?.uid;
      if (prevUid != null && next.value?.uid != prevUid) _forgetLocal();
    });
    final local = ref.read(localSettingsProvider);
    final email = local.getString(_emailKey);
    final scan = local.getInt(_scanKey);
    return GmailState(
      connection: email == null
          ? GmailConnection.disconnected
          : GmailConnection.connected,
      email: email,
      lastScan: scan == null ? null : DateTime.fromMillisecondsSinceEpoch(scan),
    );
  }

  GmailAuthorizer get _auth => ref.read(gmailAuthorizerProvider);

  Set<String> get _dismissed =>
      (ref.read(localSettingsProvider).getStringList(_dismissedKey) ?? const [])
          .toSet();

  /// Explicit, user-initiated connection. Requests gmail.readonly only.
  Future<bool> connect() async {
    try {
      final grant = await _auth.connect();
      _token = grant.accessToken;
      final api = ref.read(gmailApiFactoryProvider)(grant.accessToken);
      final mailbox = await api.profileEmail();
      final email = mailbox ?? grant.email;
      await ref.read(localSettingsProvider).setString(_emailKey, email);
      state = state.copyWith(
        connection: GmailConnection.connected,
        email: () => email,
        message: () => null,
      );
      return true;
    } on GmailAuthException catch (e) {
      state = state.copyWith(
        message: () => switch (e.failure) {
          GmailAuthFailure.cancelled =>
            'Connection cancelled. Nothing was accessed.',
          GmailAuthFailure.denied => 'Gmail access was not granted.',
          GmailAuthFailure.notConfigured => 'Gmail access is not configured for this build yet (OAuth setup required).',
          GmailAuthFailure.unavailable =>
            'Google sign-in is not available on this device.',
        },
      );
      return false;
    } on GmailApiException catch (e) {
      state = state.copyWith(message: () => _apiMessage(e.failure));
      return false;
    }
  }

  /// Searches the last 12 months and builds the review queue. Nothing is
  /// imported; raw messages are discarded after parsing.
  Future<void> scan() async {
    final email = state.email;
    if (email == null || state.scanning) return;
    state = state.copyWith(scanning: true, message: () => null);
    try {
      // Duplicate detection needs the ledger. Wait for it (it may not be
      // loaded yet); if it cannot be loaded, do not scan at all rather than
      // offer already-tracked services as new.
      final existing = await _ledgerForDuplicateCheck();
      if (existing == null) {
        state = state.copyWith(
          scanning: false,
          message: () =>
              'Your subscriptions could not be loaded, so OneVault cannot '
              'check for duplicates. Nothing was scanned. Try again.',
        );
        return;
      }
      var token = _token ?? await _auth.silentAccessToken(email);
      if (token == null) {
        _needsReconnect(
          'Your Gmail authorization expired. Reconnect to scan again.',
        );
        return;
      }
      List<GmailMessage> messages;
      try {
        messages = await _fetch(token);
      } on GmailApiException catch (e) {
        if (e.failure != GmailFailure.unauthorized) rethrow;
        // Token expired or was revoked: drop it and try once silently.
        await _auth.clearToken(token);
        _token = null;
        token = await _auth.silentAccessToken(email);
        if (token == null) {
          _needsReconnect(
            'Gmail access was revoked or expired. Reconnect to continue.',
          );
          return;
        }
        messages = await _fetch(token);
      }
      _token = token;
      final candidates = buildCandidates(
        messages,
        existing: existing,
        dismissed: _dismissed,
        preferredCurrency: ref.read(preferredCurrencyProvider),
      );
      final now = ref.read(clockProvider)();
      await ref
          .read(localSettingsProvider)
          .setInt(_scanKey, now.millisecondsSinceEpoch);
      state = state.copyWith(
        scanning: false,
        candidates: candidates,
        lastScan: () => now,
        scannedCount: messages.length,
        message: () => candidates.isEmpty
            ? 'No new subscription emails found in the last $gmailSearchMonths months.'
            : null,
      );
    } on GmailApiException catch (e) {
      if (e.failure == GmailFailure.unauthorized ||
          e.failure == GmailFailure.missingScope) {
        _needsReconnect(_apiMessage(e.failure));
      } else {
        state = state.copyWith(
          scanning: false,
          message: () => _apiMessage(e.failure),
        );
      }
    } catch (e, st) {
      AppLog.error('gmail', 'scan failed', e, st);
      state = state.copyWith(
        scanning: false,
        message: () => 'The scan failed. Try again later.',
      );
    }
  }

  /// The current ledger, or null when it cannot be loaded. Holds a listener
  /// while waiting: Riverpod pauses providers nobody listens to, so a bare
  /// read could return nothing (or never complete).
  Future<List<Subscription>?> _ledgerForDuplicateCheck() async {
    final listener = ref.listen(subscriptionsProvider, (_, _) {});
    try {
      return await ref
          .read(subscriptionsProvider.future)
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      AppLog.warn('gmail', 'ledger unavailable for duplicate check', e);
      return null;
    } finally {
      listener.close();
    }
  }

  Future<List<GmailMessage>> _fetch(String token) async {
    final api = ref.read(gmailApiFactoryProvider)(token);
    final mailbox = await api.profileEmail();
    if (mailbox != null &&
        state.email != null &&
        mailbox.toLowerCase() != state.email!.toLowerCase()) {
      throw const GmailApiException(
        GmailFailure.unauthorized,
        'account changed',
      );
    }
    final ids = await api.search(gmailSearchQuery());
    final out = <GmailMessage>[];
    for (final id in ids) {
      try {
        out.add(await api.message(id));
      } on GmailApiException catch (e) {
        if (e.failure == GmailFailure.unauthorized) rethrow;
        AppLog.warn('gmail', 'skipping one message (${e.failure.name})');
      }
    }
    return out;
  }

  void _needsReconnect(String message) {
    _token = null;
    state = state.copyWith(
      connection: GmailConnection.needsReconnect,
      scanning: false,
      message: () => message,
    );
  }

  String _apiMessage(GmailFailure f) => switch (f) {
    GmailFailure.unauthorized =>
      'Gmail access was revoked or expired. Reconnect to continue.',
    GmailFailure.missingScope =>
      'Read-only Gmail permission was not granted. Reconnect and allow it.',
    GmailFailure.apiDisabled => 'The Gmail API is not enabled for this app’s Google Cloud project (setup required).',
    GmailFailure.rateLimited => 'Gmail is busy. Try again in a few minutes.',
    GmailFailure.network => 'No connection. Check your network and try again.',
    GmailFailure.unknown => 'Gmail could not be reached. Try again later.',
  };

  /// Hides a candidate from future scans on this device.
  Future<void> dismiss(GmailCandidate c) async {
    final set = _dismissed..add(c.sourceRef);
    await ref
        .read(localSettingsProvider)
        .setStringList(_dismissedKey, set.toList());
    state = state.copyWith(
      candidates: state.candidates
          .where((x) => x.sourceRef != c.sourceRef)
          .toList(),
    );
  }

  /// Removes a candidate after the user confirmed and saved it.
  void markImported(GmailCandidate c) => state = state.copyWith(
    candidates: state.candidates
        .where((x) => x.sourceRef != c.sourceRef)
        .toList(),
  );

  /// Revokes access at Google (when a token can be obtained) and clears
  /// everything local. Reports only what Google actually confirmed.
  Future<DisconnectOutcome> disconnect() async {
    final outcome = await _revoke();
    await _forgetLocal();
    state = GmailState(message: outcome.message);
    return outcome;
  }

  /// Called by sign-out before Google sign-in state is cleared, so silent
  /// authorization can still obtain a token to revoke with.
  Future<DisconnectOutcome?> revokeForSignOut() async {
    if (state.email == null) return null;
    final outcome = await _revoke();
    await _forgetLocal();
    return outcome;
  }

  Future<DisconnectOutcome> _revoke() async {
    try {
      // After a restart no token is cached; try silent authorization so the
      // grant can actually be revoked at Google.
      final email = state.email;
      final token =
          _token ??
          (email == null ? null : await _auth.silentAccessToken(email));
      final result = await _auth.disconnect(token);
      return switch (result) {
        RevokeResult.revoked => DisconnectOutcome.revoked,
        null => DisconnectOutcome.notAttempted,
        _ => DisconnectOutcome.unconfirmed,
      };
    } catch (e) {
      AppLog.warn('gmail', 'revoke failed', e);
      return DisconnectOutcome.unconfirmed;
    }
  }

  /// Clears in-memory and device state for the Gmail connection.
  Future<void> _forgetLocal() async {
    _token = null;
    final local = ref.read(localSettingsProvider);
    await local.remove(_emailKey);
    await local.remove(_scanKey);
    await local.remove(_dismissedKey);
    state = const GmailState();
  }
}

final gmailControllerProvider = NotifierProvider<GmailController, GmailState>(
  GmailController.new,
);

/// Pure: turns messages into a de-duplicated review queue. One candidate
/// per merchant (the most recent email), skipping dismissed and already
/// imported emails, and flagging services already in the ledger.
List<GmailCandidate> buildCandidates(
  List<GmailMessage> messages, {
  required List<Subscription> existing,
  required Set<String> dismissed,
  required String preferredCurrency,
}) {
  final imported = existing.map((s) => s.sourceRef).whereType<String>().toSet();
  final byMerchant = <String, GmailCandidate>{};
  final counts = <String, int>{};
  final sorted = [...messages]
    ..sort((a, b) => (b.date ?? _noDate).compareTo(a.date ?? _noDate));
  for (final m in sorted) {
    final ref = gmailSourceRef(m.id);
    if (dismissed.contains(ref) || imported.contains(ref)) continue;
    final x = ReceiptParser.parse(
      m.text,
      hints: ParseHints(
        senderName: m.senderName,
        senderDomain: m.senderDomain,
        subject: m.subject,
        messageDate: m.date,
        preferredCurrency: preferredCurrency,
      ),
    );
    if (!isImportCandidate(x)) continue;
    final key = normalizeServiceName(x.merchant.value!);
    counts[key] = (counts[key] ?? 0) + 1;
    byMerchant.putIfAbsent(
      key,
      () => GmailCandidate(
        sourceRef: ref,
        senderLabel: (m.senderName ?? m.senderDomain ?? 'Unknown sender')
            .trim(),
        messageDate: m.date,
        extraction: x,
        occurrences: 0,
      ),
    );
  }
  return [
    for (final e in byMerchant.entries)
      _classify(
        GmailCandidate(
          sourceRef: e.value.sourceRef,
          senderLabel: e.value.senderLabel,
          messageDate: e.value.messageDate,
          extraction: e.value.extraction,
          occurrences: counts[e.key] ?? 1,
        ),
        existing,
      ),
  ];
}

GmailCandidate _classify(GmailCandidate c, List<Subscription> existing) {
  final x = c.extraction;
  final probe = Subscription(
    id: '',
    serviceName: c.merchant,
    serviceId: x.serviceId,
    amountMinor: x.amountMinor.value ?? 0,
    currency: x.currency.value ?? 'XXX',
    interval: x.interval.value ?? BillingInterval.monthly,
    startDate: c.messageDate ?? _noDate,
    firstBillingDate: c.messageDate ?? _noDate,
    category: x.category,
    status: SubscriptionStatus.active,
  );
  final match = findPossibleDuplicates(probe, existing).firstOrNull;
  if (match == null) return c;
  final s = match.existing;
  final amount = x.amountMinor.value;
  if (amount != null &&
      x.currency.value == s.currency &&
      amount != s.amountMinor) {
    return c.withStatus(CandidateStatus.priceDiffers, s.id);
  }
  return c.withStatus(CandidateStatus.alreadyTracked, s.id);
}

/// Sort/anchor fallback for messages without a date.
final _noDate = LocalDate(2000, 1, 1);
