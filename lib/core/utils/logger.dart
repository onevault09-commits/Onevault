import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Minimal structured logger. Never log personal data, tokens or email
/// content; log codes and identifiers only.
abstract final class AppLog {
  static void info(String tag, String message) =>
      developer.log(message, name: 'onevault.$tag', level: 800);

  static void warn(String tag, String message, [Object? error]) =>
      developer.log(message, name: 'onevault.$tag', level: 900, error: error);

  static void error(
    String tag,
    String message,
    Object error, [
    StackTrace? stack,
  ]) {
    developer.log(
      message,
      name: 'onevault.$tag',
      level: 1000,
      error: error,
      stackTrace: stack,
    );
    if (kDebugMode) {
      debugPrint('[onevault.$tag] $message: $error');
    }
  }
}
