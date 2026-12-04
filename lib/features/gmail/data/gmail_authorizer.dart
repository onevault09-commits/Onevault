import 'package:google_sign_in/google_sign_in.dart';

import '../../../shared/google_sign_in_init.dart';
import '../domain/gmail_models.dart';
import 'gmail_api.dart';

/// Result of connecting Gmail.
class GmailGrant {
  const GmailGrant({required this.email, required this.accessToken});
  final String email;
  final String accessToken;
}

enum GmailAuthFailure { cancelled, denied, notConfigured, unavailable }

class GmailAuthException implements Exception {
  const GmailAuthException(this.failure, [this.detail]);
  final GmailAuthFailure failure;
  final String? detail;
}

/// Port for the separate, explicit Gmail authorization.
abstract interface class GmailAuthorizer {
  /// Interactive: lets the user choose an account and consent to the
  /// read-only scope.
  Future<GmailGrant> connect();

  /// Non-interactive token for a previously connected [email]; null when
  /// the user must reconnect (expired, revoked or different account).
  Future<String?> silentAccessToken(String email);

  /// Drops a cached token that the API rejected.
  Future<void> clearToken(String token);

  /// Revokes access at Google with [token] and forgets the cached token.
  /// Returns null when no token was available, so nothing could be revoked.
  Future<RevokeResult?> disconnect(String? token);
}

/// google_sign_in v7 implementation. Authorization is separate from
/// OneVault sign-in: the Gmail scope is only requested here.
class GoogleGmailAuthorizer implements GmailAuthorizer {
  GoogleGmailAuthorizer(this._google, this._revoke);

  final GoogleSignIn _google;
  final Future<RevokeResult> Function(String token) _revoke;

  static const _scopes = [gmailReadonlyScope];

  @override
  Future<GmailGrant> connect() async {
    try {
      await ensureGoogleSignInInitialized(_google);
      final account = await _google.authenticate();
      final authz = await account.authorizationClient.authorizeScopes(_scopes);
      return GmailGrant(email: account.email, accessToken: authz.accessToken);
    } on GoogleSignInException catch (e) {
      throw GmailAuthException(switch (e.code) {
        GoogleSignInExceptionCode.canceled ||
        GoogleSignInExceptionCode.interrupted => GmailAuthFailure.cancelled,
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          GmailAuthFailure.notConfigured,
        GoogleSignInExceptionCode.uiUnavailable => GmailAuthFailure.unavailable,
        _ => GmailAuthFailure.denied,
      }, e.description);
    }
  }

  @override
  Future<String?> silentAccessToken(String email) async {
    try {
      await ensureGoogleSignInInitialized(_google);
      final account = await _google.attemptLightweightAuthentication();
      if (account == null ||
          account.email.toLowerCase() != email.toLowerCase()) {
        return null;
      }
      final authz = await account.authorizationClient.authorizationForScopes(
        _scopes,
      );
      return authz?.accessToken;
    } on GoogleSignInException {
      return null;
    }
  }

  @override
  Future<void> clearToken(String token) async {
    try {
      await _google.authorizationClient.clearAuthorizationToken(
        accessToken: token,
      );
    } catch (_) {}
  }

  @override
  Future<RevokeResult?> disconnect(String? token) async {
    if (token == null) return null;
    final result = await _revoke(token);
    await clearToken(token);
    return result;
  }
}
