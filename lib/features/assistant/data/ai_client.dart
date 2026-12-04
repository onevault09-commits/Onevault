import 'dart:async';
import 'dart:io';

import 'package:firebase_ai/firebase_ai.dart';

import '../../../core/config/app_config.dart';
import '../../../core/utils/logger.dart';

enum AiFailure {
  /// The user has not turned AI on.
  disabled,

  /// Firebase AI Logic is not enabled for the project (manual setup).
  notConfigured,
  quotaExceeded,
  offline,
  unsupportedLocation,

  /// Empty or blocked answer.
  invalidResponse,
  unknown,
}

class AiException implements Exception {
  const AiException(this.failure, [this.detail]);
  final AiFailure failure;
  final String? detail;

  String get message => switch (failure) {
    AiFailure.disabled =>
      'The AI assistant is off. Turn it on in Settings › AI assistant.',
    AiFailure.notConfigured => 'The AI assistant is not set up for this app yet (Firebase AI Logic must be enabled).',
    AiFailure.quotaExceeded =>
      'The free AI limit has been reached. Try again later.',
    AiFailure.offline => 'No connection. The assistant needs the internet.',
    AiFailure.unsupportedLocation =>
      'The AI service is not available in your region.',
    AiFailure.invalidResponse =>
      'The assistant could not produce an answer. Try rephrasing.',
    AiFailure.unknown =>
      'The assistant is unavailable right now. Try again later.',
  };

  @override
  String toString() => 'AiException(${failure.name}) $detail';
}

/// Port for text generation, so the assistant is testable without network.
abstract interface class AiClient {
  Future<String> generate({required String system, required String prompt});
}

/// Firebase AI Logic with the Gemini Developer API. No API key is embedded
/// in the app; access goes through the Firebase project.
class FirebaseAiClient implements AiClient {
  /// One model per system prompt (assistant, receipt, email draft).
  final _models = <String, GenerativeModel>{};

  GenerativeModel _get(String system) =>
      _models[system] ??= FirebaseAI.googleAI().generativeModel(
        model: AppConfig.aiModel,
        systemInstruction: Content.system(system),
        generationConfig: GenerationConfig(
          temperature: 0.2,
          maxOutputTokens: 800,
        ),
      );

  @override
  Future<String> generate({
    required String system,
    required String prompt,
  }) async {
    try {
      final res = await _get(system)
          .generateContent([Content.text(prompt)])
          .timeout(const Duration(seconds: 40));
      final text = res.text?.trim();
      if (text == null || text.isEmpty) {
        throw const AiException(AiFailure.invalidResponse);
      }
      return text;
    } on AiException {
      rethrow;
    } on ServiceApiNotEnabled catch (e) {
      throw AiException(AiFailure.notConfigured, e.message);
    } on InvalidApiKey catch (e) {
      throw AiException(AiFailure.notConfigured, e.message);
    } on QuotaExceeded catch (e) {
      throw AiException(AiFailure.quotaExceeded, e.message);
    } on UnsupportedUserLocation {
      throw const AiException(AiFailure.unsupportedLocation);
    } on SocketException {
      throw const AiException(AiFailure.offline);
    } on TimeoutException {
      throw const AiException(AiFailure.offline);
    } on FirebaseAIException catch (e) {
      AppLog.warn('ai', 'AI request failed', e.message);
      final m = e.message.toLowerCase();
      if (m.contains('not found') || m.contains('not supported')) {
        throw AiException(AiFailure.notConfigured, e.message);
      }
      throw AiException(AiFailure.unknown, e.message);
    } catch (e) {
      AppLog.warn('ai', 'AI request failed', e);
      if ('$e'.contains('SocketException') ||
          '$e'.contains('Failed host lookup')) {
        throw const AiException(AiFailure.offline);
      }
      throw const AiException(AiFailure.unknown);
    }
  }
}
