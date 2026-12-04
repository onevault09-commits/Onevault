import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';
import '../../analytics/domain/insights.dart';
import '../../subscriptions/domain/billing.dart';
import '../../subscriptions/domain/subscription.dart';

/// Removes personal or sensitive fragments from free text before it is sent
/// to the AI provider: email addresses, links and long digit runs (card,
/// account or phone numbers).
String sanitizeForAi(String text, {int maxLength = 80}) {
  var s = text
      .replaceAll(RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+'), '[email]')
      .replaceAll(RegExp(r'https?://\S+|www\.\S+'), '[link]')
      .replaceAll(RegExp(r'(\d[\s-]?){8,}'), '[number]')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (s.length > maxLength) s = s.substring(0, maxLength);
  return s;
}

/// Minimal, deterministic facts about the user's ledger sent with a
/// question. Never includes notes, websites, receipts, Gmail content or the
/// account email. All numbers are computed on the device.
class AiFacts {
  const AiFacts(this.text, this.allowedAmounts);

  /// The facts block placed in the prompt.
  final String text;

  /// Every amount present in the facts, per currency (minor units), used to
  /// check that answers do not invent figures.
  final Map<String, Set<int>> allowedAmounts;

  static const maxSubscriptions = 60;

  static AiFacts build(
    List<Subscription> subs,
    Insights insights,
    LocalDate today,
  ) {
    final allowed = <String, Set<int>>{};
    String money(Money m) {
      (allowed[m.currency] ??= <int>{}).add(m.minor);
      return format(m, forceDecimals: true);
    }

    final b = StringBuffer()
      ..writeln('Today: ${today.toIso()}')
      ..writeln(
        'Period: ${insights.from.toIso()} to ${insights.to.toIso()} (${insights.range.label})',
      )
      ..writeln(
        'Counts: ${insights.activeCount} active, ${insights.trialCount} free trials, '
        '${insights.pausedCount} paused, ${insights.cancelledCount} cancelled',
      )
      ..writeln('Totals by currency (never combine currencies):');
    for (final c in insights.byCurrency.values) {
      b.writeln(
        '- ${c.currency}: billed in period ${money(c.total)}; previous period '
        '${money(Money(c.previousBilledMinor, c.currency))}; average per month '
        '${money(c.averageMonthly)}; current monthly cost ${money(c.runRateMonthly)}; '
        'current yearly cost ${money(c.runRateYearly)}',
      );
      for (final cat in c.categories) {
        b.writeln(
          '  category ${cat.category.label}: ${money(Money(cat.monthlyMinor, c.currency))} per month (${cat.percent}%)',
        );
      }
    }
    b.writeln('Subscriptions:');
    final listed = subs.where((s) => !s.archived).take(maxSubscriptions);
    for (final s in listed) {
      final next = Billing.nextCharge(s, today);
      final parts = [
        sanitizeForAi(s.serviceName),
        if (s.plan.trim().isNotEmpty) 'plan ${sanitizeForAi(s.plan)}',
        '${money(s.price)} per ${s.interval.per}',
        if (s.interval != BillingInterval.monthly)
          '(${money(Money(Billing.monthlyEquivalentMinor(s.amountMinor, s.interval), s.currency))} per month)',
        'status ${s.status.label}',
        'category ${s.category.label}',
        if (next != null) 'next charge ${next.toIso()}',
        if (s.trialEndDate != null) 'trial ends ${s.trialEndDate!.toIso()}',
      ];
      b.writeln('- ${parts.join(', ')}');
    }
    return AiFacts(b.toString(), allowed);
  }
}

/// System instructions for every assistant request.
const assistantSystemPrompt = '''
You are OneVault's subscription assistant. Rules:
- Use ONLY the facts provided. Do not invent subscriptions, amounts, dates or links.
- Never add or convert amounts across different currencies.
- If the facts do not answer the question, say you are not sure.
- OneVault cannot cancel subscriptions or send emails. Never say a subscription
  was cancelled; the user must cancel with the provider.
- Do not give links unless they appear in the facts.
- Be brief and practical. Plain text, no markdown tables.
''';

/// Amounts in an answer that do not appear in the supplied facts.
List<String> unverifiedAmounts(String answer, AiFacts facts) {
  final out = <String>[];
  final re = RegExp(
    r'(PKR|USD|EUR|GBP|INR|AED|SAR|Rs\.?|\$|€|£|₹)\s?(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{1,2}))?',
  );
  for (final m in re.allMatches(answer)) {
    final symbol = m.group(1)!.replaceAll('.', '');
    final currency = switch (symbol) {
      'Rs' => 'PKR',
      r'$' => 'USD',
      '€' => 'EUR',
      '£' => 'GBP',
      '₹' => 'INR',
      _ => symbol,
    };
    final whole = int.parse(m.group(2)!.replaceAll(',', ''));
    final frac = int.parse((m.group(3) ?? '0').padRight(2, '0'));
    final minor = whole * 100 + frac;
    final allowed = facts.allowedAmounts[currency] ?? const <int>{};
    if (!allowed.contains(minor)) out.add(m.group(0)!);
  }
  return out;
}
