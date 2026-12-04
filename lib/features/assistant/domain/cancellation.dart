import '../../subscriptions/domain/service_catalog.dart';
import '../../subscriptions/domain/subscription.dart';

/// How to cancel a subscription. Links and steps come only from the curated
/// catalogue; unknown services get generic guidance and no link.
class CancellationGuide {
  const CancellationGuide({
    required this.steps,
    required this.curated,
    this.manageUrl,
    this.supportEmail,
  });

  final List<String> steps;

  /// True when the steps are curated for this specific service.
  final bool curated;

  /// Official management page (curated only, https only).
  final Uri? manageUrl;
  final String? supportEmail;

  static const genericSteps = [
    'Sign in on the provider’s website or app.',
    'Open Account, Settings, Billing or Subscription.',
    'Choose Cancel or Turn off auto-renew and confirm.',
    'If you subscribed through Google Play, cancel it in Play Store › Payments & subscriptions.',
    'Keep the confirmation email as proof.',
  ];

  static CancellationGuide forSubscription(Subscription s) {
    final service = catalogById(s.serviceId) ?? matchCatalog(s.serviceName);
    if (service == null || service.cancelSteps.isEmpty) {
      return const CancellationGuide(steps: genericSteps, curated: false);
    }
    final url = service.manageUrl == null
        ? null
        : Uri.tryParse(service.manageUrl!);
    return CancellationGuide(
      steps: service.cancelSteps,
      curated: true,
      manageUrl: url != null && url.scheme == 'https' ? url : null,
      supportEmail: service.supportEmail,
    );
  }
}

/// An editable cancellation email. OneVault never sends it: the user's own
/// email app opens with it pre-filled.
class CancellationDraft {
  const CancellationDraft({
    required this.to,
    required this.subject,
    required this.body,
  });

  final String to;
  final String subject;
  final String body;

  static CancellationDraft build(
    Subscription s, {
    required String customerName,
    required String accountEmail,
    String? to,
  }) {
    final planName = s.plan.trim();
    final plan = planName.isEmpty
        ? ''
        : planName.toLowerCase().endsWith('plan')
        ? ' ($planName)'
        : ' ($planName plan)';
    final name = customerName.trim().isEmpty
        ? '[Your name]'
        : customerName.trim();
    return CancellationDraft(
      to: to ?? '',
      subject: 'Cancel my ${s.serviceName} subscription',
      body:
          'Hello ${s.serviceName} support,\n\n'
          'Please cancel my ${s.serviceName} subscription$plan and stop all future '
          'charges, effective at the end of the current billing period.\n\n'
          'Account email: $accountEmail\n\n'
          'Please confirm the cancellation in writing and let me know the date my '
          'access ends.\n\n'
          'Thank you,\n$name',
    );
  }

  /// `mailto:` URI with RFC 6068 encoding (spaces as %20, not '+').
  Uri mailtoUri() {
    final query = [
      'subject=${Uri.encodeComponent(subject)}',
      'body=${Uri.encodeComponent(body)}',
    ].join('&');
    return Uri.parse(
      'mailto:${Uri.encodeComponent(to.trim()).replaceAll('%40', '@')}?$query',
    );
  }
}
