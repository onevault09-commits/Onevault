import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/receipts/domain/draft_mapper.dart';
import 'package:onevault/features/receipts/domain/receipt_extraction.dart';
import 'package:onevault/features/receipts/domain/receipt_parser.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:onevault/features/subscriptions/domain/subscription_draft.dart';

ReceiptExtraction p(String text, {ParseHints hints = const ParseHints()}) =>
    ReceiptParser.parse(text, hints: hints);

LocalDate d(String s) => LocalDate.tryParse(s)!;

void main() {
  group('clear receipts', () {
    test('Netflix receipt in PKR', () {
      final x = p('''
NETFLIX
Your receipt
Date: 06 Sep 2026
Standard Plan
Monthly membership
Total: Rs 1,100.00
Next billing date: 06 Oct 2026
''');
      expect(x.merchant.value, 'Netflix');
      expect(x.merchant.isCertain, isTrue);
      expect(x.serviceId, 'netflix');
      expect(x.category, SubscriptionCategory.streaming);
      expect(x.amountMinor.value, 110000);
      expect(x.amountMinor.isCertain, isTrue);
      expect(x.currency.value, 'PKR');
      expect(x.currency.confidence, Confidence.uncertain); // "Rs" is ambiguous
      expect(x.transactionDate.value, d('2026-09-06'));
      expect(x.transactionDate.isCertain, isTrue);
      expect(x.renewalDate.value, d('2026-10-06'));
      expect(x.interval.value, BillingInterval.monthly);
      expect(x.interval.isCertain, isTrue);
      expect(x.kind, ReceiptKind.subscription);
      expect(x.plan.value, 'Standard');
      expect(x.isTrial, isFalse);
    });

    test('explicit PKR code is certain', () {
      final x = p('Spotify Premium\nAmount paid PKR 349\n10/09/2026');
      expect(x.amountMinor.value, 34900);
      expect(x.currency.value, 'PKR');
      expect(x.currency.isCertain, isTrue);
    });

    test('US dollars with US\$ prefix and yearly plan', () {
      final x = p(
        'GitHub\nReceipt\nGitHub Pro (yearly)\nAmount charged: US\$48.00\nSeptember 2, 2026',
      );
      expect(x.serviceId, 'github');
      expect(x.amountMinor.value, 4800);
      expect(x.currency.value, 'USD');
      expect(x.currency.isCertain, isTrue);
      expect(x.interval.value, BillingInterval.yearly);
      expect(x.transactionDate.value, d('2026-09-02'));
    });

    test('euro with decimal comma', () {
      final x = p('Some Cloud GmbH\nRechnung\nTotal: 9,99 €\n2026-09-01');
      expect(x.amountMinor.value, 999);
      expect(x.currency.value, 'EUR');
      expect(x.transactionDate.value, d('2026-09-01'));
    });

    test('european thousands separators', () {
      final x = p('Total EUR 1.234,56');
      expect(x.amountMinor.value, 123456);
    });

    test('pound sterling and per-month wording', () {
      final x = p('Disney+\nYou paid £7.99 per month\n1 Aug 2026');
      expect(x.amountMinor.value, 799);
      expect(x.currency.value, 'GBP');
      expect(x.interval.value, BillingInterval.monthly);
    });

    test('yen has no minor digits', () {
      final x = p('Total JPY 1,500');
      expect(x.amountMinor.value, 1500);
      expect(x.currency.value, 'JPY');
    });
  });

  group('ambiguous amounts', () {
    test('prefers the labelled total over subtotal, tax and discount', () {
      final x = p('''
Adobe
Subtotal Rs 2,500.00
Tax Rs 400.00
Discount Rs 200.00
Total Rs 2,700.00
''');
      expect(x.amountMinor.value, 270000);
      expect(x.amountMinor.isCertain, isTrue);
      expect(x.amountCandidates.length, greaterThanOrEqualTo(4));
    });

    test('two different totals are flagged as uncertain', () {
      final x = p('Total Rs 500\nTotal Rs 650');
      expect(x.amountMinor.confidence, Confidence.uncertain);
      expect(x.amountMinor.reason, 'Several possible amounts');
    });

    test('unlabelled amount is uncertain', () {
      final x = p('Notion\nRs 500');
      expect(x.amountMinor.value, 50000);
      expect(x.amountMinor.confidence, Confidence.uncertain);
    });

    test('bare dollar sign is an uncertain USD', () {
      final x = p('Total \$12.99');
      expect(x.currency.value, 'USD');
      expect(x.currency.confidence, Confidence.uncertain);
    });

    test('Rs follows the preferred currency when it is INR', () {
      final x = p(
        'Total Rs 199',
        hints: const ParseHints(preferredCurrency: 'INR'),
      );
      expect(x.currency.value, 'INR');
    });

    test('missing amount is reported, not invented', () {
      final x = p('Thank you for subscribing to our newsletter');
      expect(x.amountMinor.isMissing, isTrue);
      expect(x.currency.isMissing, isTrue);
    });

    test('dates, times and order numbers are not amounts', () {
      final x = p('Order no 123456\nDate 10/09/2026 14:30\nTotal Rs 250');
      expect(x.amountCandidates.map((c) => c.minor), isNot(contains(1000)));
      expect(x.amountMinor.value, 25000);
    });
  });

  group('dates', () {
    test('day-first numeric dates', () {
      expect(
        p('Date: 25/08/2026\nTotal Rs 1').transactionDate.value,
        d('2026-08-25'),
      );
    });

    test('month-first when the day cannot be a month', () {
      expect(
        p('Date: 08/25/2026\nTotal Rs 1').transactionDate.value,
        d('2026-08-25'),
      );
    });

    test('ambiguous numeric dates assume day-first but are uncertain', () {
      final x = p('Date: 03/04/2026\nTotal Rs 1');
      expect(x.transactionDate.value, d('2026-04-03'));
      expect(x.transactionDate.confidence, Confidence.uncertain);
    });

    test('impossible dates are ignored', () {
      final x = p('Date: 31/02/2026\nTotal Rs 1');
      expect(x.transactionDate.value, isNull);
    });

    test('textual formats', () {
      expect(
        p('Paid on 3rd March 2026').transactionDate.value,
        d('2026-03-03'),
      );
      expect(
        p('Invoice date Mar 3, 2026').transactionDate.value,
        d('2026-03-03'),
      );
      expect(p('Billed on 2026-03-03').transactionDate.value, d('2026-03-03'));
    });

    test('falls back to the email date, marked uncertain', () {
      final x = p(
        'Total Rs 1',
        hints: ParseHints(messageDate: d('2026-07-14')),
      );
      expect(x.transactionDate.value, d('2026-07-14'));
      expect(x.transactionDate.confidence, Confidence.uncertain);
    });

    test('renewal dates are not used as the transaction date', () {
      final x = p(
        'Your plan renews on 14 Oct 2026\nPaid on 14 Sep 2026\nTotal Rs 10',
      );
      expect(x.transactionDate.value, d('2026-09-14'));
      expect(x.renewalDate.value, d('2026-10-14'));
    });
  });

  group('billing cycles', () {
    test('keywords', () {
      expect(p('billed annually').interval.value, BillingInterval.yearly);
      expect(p('Quarterly plan').interval.value, BillingInterval.quarterly);
      expect(p('every 6 months').interval.value, BillingInterval.halfYearly);
      expect(p('Rs 99/week').interval.value, BillingInterval.weekly);
      expect(p('Rs 99/mo').interval.value, BillingInterval.monthly);
    });

    test('inferred from transaction and renewal dates (uncertain)', () {
      final x = p('Paid on 01 Jan 2026\nRenews on 01 Jan 2027\nTotal Rs 1');
      expect(x.interval.value, BillingInterval.yearly);
      expect(x.interval.confidence, Confidence.uncertain);
    });

    test('conflicting periods are uncertain', () {
      final x = p('Billed annually — just Rs 250 per month');
      expect(x.interval.value, BillingInterval.yearly);
      expect(x.interval.confidence, Confidence.uncertain);
    });

    test('unstated cycle is missing', () {
      expect(p('Total Rs 300').interval.isMissing, isTrue);
    });
  });

  group('trials', () {
    test('explicit trial end date', () {
      final x = p(
        'Welcome to ChatGPT Plus\nYour free trial ends on 20 Sep 2026\nThen USD 20.00/month',
      );
      expect(x.isTrial, isTrue);
      expect(x.trialEnd.value, d('2026-09-20'));
      expect(x.trialEnd.isCertain, isTrue);
      expect(x.amountMinor.value, 2000);
      expect(x.interval.value, BillingInterval.monthly);
    });

    test('trial length is converted to an end date (uncertain)', () {
      final x = p('Start your 7-day free trial\nDate: 10 Sep 2026');
      expect(x.isTrial, isTrue);
      expect(x.trialEnd.value, d('2026-09-17'));
      expect(x.trialEnd.confidence, Confidence.uncertain);
    });
  });

  group('kinds and merchants', () {
    test('utility bills', () {
      expect(
        p('K-Electric\nElectricity bill\nAmount due Rs 5,400').kind,
        ReceiptKind.bill,
      );
    });

    test('one-off purchases are documents', () {
      expect(
        p('Hardware Store\nReceipt\nTotal Rs 1,200').kind,
        ReceiptKind.document,
      );
    });

    test('unknown merchant is guessed from the first meaningful line', () {
      final x = p(
        'RECEIPT\nCity Gym Lahore\nMonthly membership\nTotal Rs 3,000',
      );
      expect(x.merchant.value, 'City Gym Lahore');
      expect(x.merchant.confidence, Confidence.uncertain);
      expect(x.serviceId, isNull);
    });

    test('sender hint is used for unknown services', () {
      final x = p(
        'Thanks for your payment. Total Rs 900',
        hints: const ParseHints(senderName: 'Acme Learning'),
      );
      expect(x.merchant.value, 'Acme Learning');
    });

    test('blurry or empty OCR looks unreadable', () {
      expect(p('~ .. ,').looksUnreadable, isTrue);
      expect(p('').merchant.isMissing, isTrue);
    });
  });

  group('draft mapping', () {
    final today = d('2026-09-10');

    test('uncertain and missing fields are flagged for review', () {
      final x = p('RECEIPT\nCity Gym\nRs 3,000\n03/04/2026');
      final draft = draftFromExtraction(
        x,
        source: SubscriptionSource.receipt,
        fallbackCurrency: 'PKR',
        today: today,
      );
      expect(
        draft.uncertain,
        containsAll([
          DraftField.serviceName,
          DraftField.amount,
          DraftField.currency,
          DraftField.startDate,
        ]),
      );
      expect(draft.missing, contains(DraftField.interval));
      expect(draft.subscription.source, SubscriptionSource.receipt);
      expect(draft.subscription.id, isEmpty); // nothing saved yet
    });

    test('a clear receipt still requires review but flags little', () {
      final x = p('Netflix\nDate: 06 Sep 2026\nMonthly\nTotal PKR 1,100');
      final draft = draftFromExtraction(
        x,
        source: SubscriptionSource.receipt,
        fallbackCurrency: 'PKR',
        today: today,
      );
      expect(draft.uncertain, isEmpty);
      expect(draft.missing, isEmpty);
      expect(draft.subscription.amountMinor, 110000);
      expect(draft.subscription.firstBillingDate, d('2026-09-06'));
    });

    test('trial drafts anchor the first charge at the trial end', () {
      final x = p(
        'Spotify\nYour free trial ends on 20 Sep 2026\nDate 10 Sep 2026\nThen PKR 349/month',
      );
      final draft = draftFromExtraction(
        x,
        source: SubscriptionSource.gmail,
        fallbackCurrency: 'PKR',
        today: today,
        sourceRef: 'gmail:abc',
      );
      expect(draft.subscription.status, SubscriptionStatus.trial);
      expect(draft.subscription.trialEndDate, d('2026-09-20'));
      expect(draft.subscription.firstBillingDate, d('2026-09-20'));
      expect(draft.subscription.sourceRef, 'gmail:abc');
      expect(draft.subscription.validate(), isEmpty);
    });

    test('missing amount leaves the field empty instead of guessing', () {
      final x = p('Netflix\nMonthly');
      final draft = draftFromExtraction(
        x,
        source: SubscriptionSource.receipt,
        fallbackCurrency: 'PKR',
        today: today,
      );
      expect(draft.missing, contains(DraftField.amount));
    });
  });
}
