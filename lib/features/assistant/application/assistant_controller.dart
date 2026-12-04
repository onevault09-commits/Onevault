import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';
import '../../analytics/application/insights_providers.dart';
import '../../analytics/domain/insights.dart';
import '../../authentication/application/auth_providers.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../../subscriptions/domain/subscription.dart';
import '../data/ai_client.dart';
import '../domain/ai_context.dart';

final aiClientProvider = Provider<AiClient>((ref) => FirebaseAiClient());

/// Whether the user has opted in to AI (off by default).
final aiEnabledProvider = Provider<bool>(
  (ref) => ref.watch(profileProvider).value?.aiEnabled ?? false,
);

enum ChatRole { user, assistant, notice }

class ChatMessage {
  const ChatMessage(this.role, this.text, {this.unverified = const []});
  final ChatRole role;
  final String text;

  /// Amounts in an AI answer that are not in the user's ledger facts.
  final List<String> unverified;
}

class AssistantState {
  const AssistantState({this.messages = const [], this.busy = false});
  final List<ChatMessage> messages;
  final bool busy;

  AssistantState add(ChatMessage m, {bool? busy}) =>
      AssistantState(messages: [...messages, m], busy: busy ?? this.busy);
}

/// Subscription assistant. Answers are grounded in deterministic ledger
/// facts and checked for invented amounts.
class AssistantController extends Notifier<AssistantState> {
  @override
  AssistantState build() {
    ref.watch(currentUidProvider); // a new account starts a new conversation
    return const AssistantState();
  }

  static const maxQuestionLength = 500;

  Future<void> ask(String question) async {
    final q = sanitizeForAi(question, maxLength: maxQuestionLength);
    if (q.isEmpty || state.busy) return;
    state = state.add(ChatMessage(ChatRole.user, q));
    if (!ref.read(aiEnabledProvider)) {
      state = state.add(
        const ChatMessage(
          ChatRole.notice,
          'The AI assistant is off. Turn it on in Settings › AI assistant.',
        ),
      );
      return;
    }
    final subs =
        ref.read(subscriptionsProvider).value ?? const <Subscription>[];
    final today = ref.read(todayProvider);
    final insights = Insights.compute(
      subs,
      today,
      ref.read(insightRangeProvider),
      preferredCurrency: ref.read(preferredCurrencyProvider),
      events: ref.read(ledgerEventsProvider).value ?? const {},
    );
    final facts = AiFacts.build(subs, insights, today);
    state = AssistantState(messages: state.messages, busy: true);
    try {
      final answer = await ref
          .read(aiClientProvider)
          .generate(
            system: assistantSystemPrompt,
            prompt: 'FACTS\n${facts.text}\nQUESTION\n$q',
          );
      state = state.add(
        ChatMessage(
          ChatRole.assistant,
          answer,
          unverified: unverifiedAmounts(answer, facts),
        ),
        busy: false,
      );
    } on AiException catch (e) {
      state = state.add(ChatMessage(ChatRole.notice, e.message), busy: false);
    }
  }

  Future<void> explainSpending() => ask(
    'Explain my subscription spending for this period in a few sentences: '
    'what costs the most, how it changed, and one practical way to save. '
    'Use only the facts.',
  );

  void clear() => state = const AssistantState();
}

final assistantControllerProvider =
    NotifierProvider<AssistantController, AssistantState>(
      AssistantController.new,
    );

/// AI suggestions for an ambiguous receipt. Every value is checked against
/// the receipt text; nothing is saved automatically.
class AiReceiptSuggestion {
  const AiReceiptSuggestion({
    this.merchant,
    this.amountMinor,
    this.currency,
    this.date,
  });
  final String? merchant;
  final int? amountMinor;
  final String? currency;
  final LocalDate? date;

  bool get isEmpty =>
      merchant == null &&
      amountMinor == null &&
      currency == null &&
      date == null;
}

/// Prepares OCR text for the AI: long numbers (cards, accounts, phones),
/// emails and links masked; length capped.
String maskReceiptText(String text) {
  final masked = text
      .replaceAll(RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+'), '[email]')
      .replaceAll(RegExp(r'https?://\S+|www\.\S+'), '[link]')
      .replaceAll(RegExp(r'(\d[\s-]?){8,}'), '[number]');
  return masked.length > 3000 ? masked.substring(0, 3000) : masked;
}

/// Parses and verifies the AI's JSON. Values that do not appear in the
/// receipt text are dropped (the AI must not invent them).
AiReceiptSuggestion parseReceiptSuggestion(String aiJson, String receiptText) {
  final start = aiJson.indexOf('{');
  final end = aiJson.lastIndexOf('}');
  if (start < 0 || end <= start) return const AiReceiptSuggestion();
  Map<String, Object?> data;
  try {
    data = jsonDecode(aiJson.substring(start, end + 1)) as Map<String, Object?>;
  } catch (_) {
    return const AiReceiptSuggestion();
  }
  final lowerText = receiptText.toLowerCase();
  final digitsOnly = receiptText.replaceAll(RegExp(r'[^0-9]'), '');

  String? merchant = data['merchant'] is String
      ? (data['merchant'] as String).trim()
      : null;
  if (merchant != null &&
      (merchant.isEmpty || !lowerText.contains(merchant.toLowerCase()))) {
    merchant = null;
  }
  String? currency = data['currency'] is String
      ? (data['currency'] as String).toUpperCase()
      : null;
  if (currency != null && !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
    currency = null;
  }
  int? amount;
  final rawAmount = data['amount'];
  if (rawAmount is String || rawAmount is num) {
    final parsed = Money.parseMinor('$rawAmount', currency ?? 'PKR');
    if (parsed != null) {
      final whole = (parsed ~/ 100).toString();
      if (whole.isNotEmpty && digitsOnly.contains(whole)) amount = parsed;
    }
  }
  final date = data['date'] is String
      ? LocalDate.tryParse(data['date'] as String)
      : null;
  return AiReceiptSuggestion(
    merchant: merchant,
    amountMinor: amount,
    currency: amount == null ? null : currency,
    date: date,
  );
}

const _receiptSystem = '''
You read receipt text and return ONLY compact JSON:
{"merchant": string|null, "amount": string|null, "currency": "ISO code"|null, "date": "YYYY-MM-DD"|null}
Use the total actually paid. Copy values exactly as printed. Use null when unsure.
''';

const _draftSystem = '''
You improve a cancellation email written by a customer. Keep every fact
(names, plan, dates, amounts) exactly as given and add none. Polite, firm,
short. Ask the provider to confirm the cancellation in writing. Do not claim
the subscription is already cancelled. Return only the email body.
''';

/// One-off AI helpers. Both require the user's opt-in.
class AiTools {
  AiTools(this._ref);
  final Ref _ref;

  void _requireEnabled() {
    if (!_ref.read(aiEnabledProvider)) {
      throw const AiException(AiFailure.disabled);
    }
  }

  Future<AiReceiptSuggestion> interpretReceipt(String ocrText) async {
    _requireEnabled();
    final masked = maskReceiptText(ocrText);
    final json = await _ref
        .read(aiClientProvider)
        .generate(system: _receiptSystem, prompt: masked);
    return parseReceiptSuggestion(json, masked);
  }

  Future<String> improveCancellationEmail(String draft) async {
    _requireEnabled();
    return _ref
        .read(aiClientProvider)
        .generate(
          system: _draftSystem,
          prompt: sanitizeForAi(draft, maxLength: 2000),
        );
  }
}

final aiToolsProvider = Provider<AiTools>(AiTools.new);
