import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/utils/money.dart';
import 'package:onevault/features/analytics/domain/insights.dart';
import 'package:onevault/features/assistant/application/assistant_controller.dart';
import 'package:onevault/features/assistant/data/ai_client.dart';
import 'package:onevault/features/assistant/domain/ai_context.dart';
import 'package:onevault/features/assistant/domain/cancellation.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';
import 'package:onevault/features/receipts/domain/receipt.dart';
import 'package:onevault/features/receipts/domain/receipt_extraction.dart';
import 'package:onevault/features/settings/domain/data_export.dart';
import 'package:onevault/features/settings/domain/user_profile.dart';
import 'package:onevault/features/subscriptions/application/ledger_providers.dart';
import 'package:onevault/shared/providers.dart';

import 'billing_test.dart' show d, sub;

/// Scriptable AI client.
class FakeAiClient implements AiClient {
  String answer = 'ok';
  AiException? error;
  final prompts = <(String, String)>[];

  @override
  Future<String> generate({
    required String system,
    required String prompt,
  }) async {
    prompts.add((system, prompt));
    if (error != null) throw error!;
    return answer;
  }
}

void main() {
  final today = d('2026-09-10');
  final netflix = sub(id: 'n', amount: 110000, start: '2026-01-06').copyWith(
    serviceName: 'Netflix',
    serviceId: () => 'netflix',
    plan: 'Standard',
    notes: () => 'password: hunter2 card 4111 1111 1111 1111',
    website: () => 'https://secret.example.com/account?id=42',
  );
  final ledger = [
    netflix,
    sub(
      id: 'g',
      amount: 999,
      currency: 'USD',
      start: '2026-02-20',
    ).copyWith(serviceName: 'GitHub'),
    sub(id: 'x', start: '2026-03-01').copyWith(serviceName: 'Local Gym Lahore'),
  ];

  group('CSV export', () {
    test('quotes per RFC 4180 and neutralises formulas', () {
      expect(DataExport.field('plain'), 'plain');
      expect(DataExport.field('a,b'), '"a,b"');
      expect(DataExport.field('say "hi"'), '"say ""hi"""');
      expect(DataExport.field('line\nbreak'), '"line\nbreak"');
      expect(DataExport.field('=HYPERLINK("x")'), '"\'=HYPERLINK(""x"")"');
      expect(DataExport.field('+1'), '"\'+1"');
      expect(DataExport.field('@cmd'), '"\'@cmd"');
    });

    test('exact decimal amounts with currency, never floats', () {
      expect(DataExport.decimal(110050, 'PKR'), '1100.50');
      expect(DataExport.decimal(5, 'USD'), '0.05');
      expect(DataExport.decimal(1500, 'JPY'), '1500');
      expect(DataExport.decimal(1234, 'KWD'), '1.234');
    });

    test('subscriptions and receipts files have one row per record', () {
      final csv = DataExport.subscriptionsCsv(ledger);
      final lines = csv.trim().split('\r\n');
      expect(lines, hasLength(4));
      expect(lines.first, startsWith('service,plan,amount,currency'));
      expect(csv, contains('Netflix,Standard,1100.00,PKR,monthly'));
      final receipts = DataExport.receiptsCsv([
        Receipt(
          id: '1',
          merchant: 'Spotify',
          amountMinor: 34900,
          currency: 'PKR',
          date: today,
          kind: ReceiptKind.subscription,
          source: ReceiptSource.camera,
        ),
      ]);
      expect(receipts, contains('Spotify,,349.00,PKR,2026-09-10,subscription'));
    });
  });

  group('AI privacy and grounding', () {
    test('sanitising removes emails, links and long numbers', () {
      final s = sanitizeForAi(
        'Mail me at a.b@example.com, card 4111 1111 1111 1111, see https://x.y/z',
      );
      expect(s, isNot(contains('@example.com')));
      expect(s, isNot(contains('4111')));
      expect(s, isNot(contains('https://')));
      expect(sanitizeForAi('x' * 500, maxLength: 80).length, 80);
    });

    test('facts contain ledger figures but no notes, websites or secrets', () {
      final insights = Insights.compute(
        ledger,
        today,
        InsightRange.months3,
        preferredCurrency: 'PKR',
      );
      final facts = AiFacts.build(ledger, insights, today);
      expect(facts.text, contains('Netflix'));
      expect(facts.text, contains('Rs 1,100.00 per month'));
      expect(facts.text, contains('USD'));
      expect(facts.text, isNot(contains('hunter2')));
      expect(facts.text, isNot(contains('4111')));
      expect(facts.text, isNot(contains('secret.example.com')));
      expect(facts.allowedAmounts['PKR'], contains(110000));
      expect(facts.allowedAmounts['USD'], contains(999));
    });

    test('amounts not present in the facts are flagged as unverified', () {
      final insights = Insights.compute(
        ledger,
        today,
        InsightRange.months3,
        preferredCurrency: 'PKR',
      );
      final facts = AiFacts.build(ledger, insights, today);
      expect(
        unverifiedAmounts('Netflix costs Rs 1,100.00 a month.', facts),
        isEmpty,
      );
      expect(unverifiedAmounts('GitHub is \$9.99.', facts), isEmpty);
      expect(
        unverifiedAmounts('You could save Rs 5,000 by switching.', facts),
        ['Rs 5,000'],
      );
      expect(unverifiedAmounts('About \$12 extra.', facts), [r'$12']);
    });

    test('receipt suggestions are kept only if they appear in the text', () {
      const text = 'CITY GYM LAHORE\nMonthly fee\nTotal PKR 3,000\n05/09/2026';
      final ok = parseReceiptSuggestion(
        '{"merchant":"City Gym Lahore","amount":"3000","currency":"PKR","date":"2026-09-05"}',
        text,
      );
      expect(ok.merchant, 'City Gym Lahore');
      expect(ok.amountMinor, 300000);
      expect(ok.currency, 'PKR');
      expect(ok.date, d('2026-09-05'));
      final invented = parseReceiptSuggestion(
        '{"merchant":"Gold Gym","amount":"4500","currency":"PKR"}',
        text,
      );
      expect(invented.merchant, isNull);
      expect(invented.amountMinor, isNull);
      expect(parseReceiptSuggestion('not json at all', text).isEmpty, isTrue);
    });

    test('receipt text is masked before it is sent', () {
      final m = maskReceiptText(
        'Card 4111 1111 1111 1111 billing@shop.com https://shop.com/x Total 300',
      );
      expect(m, isNot(contains('4111')));
      expect(m, isNot(contains('billing@shop.com')));
      expect(m, isNot(contains('https://')));
      expect(m, contains('Total 300'));
    });
  });

  group('assistant controller', () {
    late FakeAiClient ai;
    ProviderContainer make({required bool enabled}) {
      ai = FakeAiClient();
      final c = ProviderContainer(
        overrides: [
          aiClientProvider.overrideWithValue(ai),
          subscriptionsProvider.overrideWith((ref) => Stream.value(ledger)),
          profileProvider.overrideWith(
            (ref) => Stream.value(
              UserProfile(
                uid: 'u',
                displayName: 'U',
                email: 'u@example.com',
                aiEnabled: enabled,
              ),
            ),
          ),
          currentUidProvider.overrideWithValue('u'),
          clockProvider.overrideWithValue(() => DateTime(2026, 9, 10)),
        ],
      );
      c.listen(subscriptionsProvider, (_, _) {});
      c.listen(profileProvider, (_, _) {});
      addTearDown(c.dispose);
      return c;
    }

    Future<void> ready(ProviderContainer c) async {
      await c.read(subscriptionsProvider.future);
      await c.read(profileProvider.future);
    }

    test('disabled: nothing is sent', () async {
      final c = make(enabled: false);
      await ready(c);
      await c
          .read(assistantControllerProvider.notifier)
          .ask('How much do I spend?');
      expect(ai.prompts, isEmpty);
      expect(
        c.read(assistantControllerProvider).messages.last.role,
        ChatRole.notice,
      );
      expect(
        () => c.read(aiToolsProvider).interpretReceipt('x'),
        throwsA(isA<AiException>()),
      );
    });

    test('grounded answer with facts; invented amounts flagged', () async {
      final c = make(enabled: true);
      await ready(c);
      ai.answer =
          'Netflix is Rs 1,100.00 per month. Cancel it to save Rs 9,999.';
      await c
          .read(assistantControllerProvider.notifier)
          .ask('What is my biggest cost?');
      final (system, prompt) = ai.prompts.single;
      expect(system, contains('Use ONLY the facts'));
      expect(prompt, contains('FACTS'));
      expect(prompt, contains('Netflix'));
      expect(prompt, isNot(contains('u@example.com')));
      final m = c.read(assistantControllerProvider).messages.last;
      expect(m.role, ChatRole.assistant);
      expect(m.unverified, ['Rs 9,999']);
    });

    for (final (failure, text) in [
      (AiFailure.notConfigured, 'not set up'),
      (AiFailure.quotaExceeded, 'limit'),
      (AiFailure.offline, 'No connection'),
      (AiFailure.invalidResponse, 'could not produce'),
    ]) {
      test('failure ${failure.name} is shown clearly', () async {
        final c = make(enabled: true);
        await ready(c);
        ai.error = AiException(failure);
        await c.read(assistantControllerProvider.notifier).ask('Hi');
        final s = c.read(assistantControllerProvider);
        expect(s.busy, isFalse);
        expect(s.messages.last.role, ChatRole.notice);
        expect(s.messages.last.text, contains(text));
      });
    }
  });

  group('cancellation guidance', () {
    test(
      'curated services get curated steps and their official https link',
      () {
        final g = CancellationGuide.forSubscription(netflix);
        expect(g.curated, isTrue);
        expect(g.manageUrl.toString(), 'https://www.netflix.com/cancelplan');
      },
    );

    test('unknown services get generic steps and no invented link', () {
      final g = CancellationGuide.forSubscription(ledger.last);
      expect(g.curated, isFalse);
      expect(g.manageUrl, isNull);
      expect(g.steps, CancellationGuide.genericSteps);
    });

    test(
      'draft contains the service details and never claims cancellation',
      () {
        final draft = CancellationDraft.build(
          netflix,
          customerName: 'Qasim Zahid',
          accountEmail: 'q@example.com',
        );
        expect(draft.subject, 'Cancel my Netflix subscription');
        expect(draft.body, contains('Standard plan'));
        expect(draft.body, contains('q@example.com'));
        expect(draft.body, contains('Qasim Zahid'));
        expect(draft.body.toLowerCase(), isNot(contains('has been cancelled')));
      },
    );

    test('plan names ending in "Plan" are not doubled', () {
      final a = CancellationDraft.build(
        netflix.copyWith(plan: 'Standard Plan'),
        customerName: 'Q',
        accountEmail: 'q@x.com',
      );
      expect(a.body, contains('subscription (Standard Plan) and'));
      final b = CancellationDraft.build(
        netflix,
        customerName: 'Q',
        accountEmail: 'q@x.com',
      );
      expect(b.body, contains('subscription (Standard plan) and'));
    });

    test('plurals', () {
      expect(plural(1, 'trial'), '1 trial');
      expect(plural(2, 'trial'), '2 trials');
      expect(plural(0, 'price change'), '0 price changes');
    });

    test('mailto encodes spaces and line breaks per RFC 6068', () {
      const draft = CancellationDraft(
        to: 'help@service.com',
        subject: 'Cancel my plan',
        body: 'Line one\nLine & two',
      );
      final uri = draft.mailtoUri().toString();
      expect(uri, startsWith('mailto:help@service.com?'));
      expect(uri, contains('subject=Cancel%20my%20plan'));
      expect(uri, contains('body=Line%20one%0ALine%20%26%20two'));
      expect(uri, isNot(contains('+')));
    });
  });
}
