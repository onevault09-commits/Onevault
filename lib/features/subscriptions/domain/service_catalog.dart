import 'detection.dart';
import 'subscription.dart';

/// A known service. Brand logos are not bundled; the UI uses monograms.
class CatalogService {
  const CatalogService({
    required this.id,
    required this.name,
    required this.category,
    required this.website,
    this.manageUrl,
    this.cancelSteps = const [],
    this.aliases = const [],
    this.supportEmail,
  });

  final String id;
  final String name;
  final SubscriptionCategory category;
  final String website;

  /// Official page where the user manages or cancels the plan. Only set
  /// when curated and verified; never generated.
  final String? manageUrl;

  /// Curated, cautious steps. Providers change their flows, so the UI
  /// always tells the user to confirm on the provider's site.
  final List<String> cancelSteps;

  /// Extra names used for matching receipts and emails.
  final List<String> aliases;

  /// Official support address, if curated.
  final String? supportEmail;
}

const _webSteps = [
  'Sign in on the provider’s website or app.',
  'Open Account, Settings or Billing.',
  'Choose Subscription or Plan, then Cancel and confirm.',
  'Keep the confirmation email as proof.',
];

const _playSteps = [
  'Open the Google Play Store and tap your profile picture.',
  'Go to Payments & subscriptions › Subscriptions.',
  'Select the subscription and tap Cancel subscription.',
];

/// Common services. Links are limited to well-known official account pages.
const serviceCatalog = <CatalogService>[
  CatalogService(
    id: 'netflix',
    name: 'Netflix',
    category: SubscriptionCategory.streaming,
    website: 'https://www.netflix.com',
    manageUrl: 'https://www.netflix.com/cancelplan',
    cancelSteps: [
      'Sign in to Netflix in a browser.',
      'Open Account › Membership › Cancel membership.',
      'Confirm the cancellation. Access continues until the period ends.',
    ],
  ),
  CatalogService(
    id: 'spotify',
    name: 'Spotify',
    category: SubscriptionCategory.music,
    website: 'https://www.spotify.com',
    manageUrl: 'https://www.spotify.com/account/subscription/',
    cancelSteps: [
      'Sign in to your Spotify account page in a browser.',
      'Open Manage your plan and choose Cancel Premium.',
      'If you pay through an app store or carrier, cancel there instead.',
    ],
  ),
  CatalogService(
    id: 'youtube-premium',
    name: 'YouTube Premium',
    category: SubscriptionCategory.streaming,
    website: 'https://www.youtube.com',
    manageUrl: 'https://www.youtube.com/paid_memberships',
    aliases: ['youtube', 'youtube music'],
    cancelSteps: [
      'Open Paid memberships in YouTube while signed in.',
      'Select the membership and choose Deactivate or Cancel.',
    ],
  ),
  CatalogService(
    id: 'google-one',
    name: 'Google One',
    category: SubscriptionCategory.cloud,
    website: 'https://one.google.com',
    manageUrl: 'https://play.google.com/store/account/subscriptions',
    aliases: ['google storage'],
    cancelSteps: _playSteps,
  ),
  CatalogService(
    id: 'amazon-prime',
    name: 'Amazon Prime',
    category: SubscriptionCategory.shopping,
    website: 'https://www.amazon.com',
    manageUrl: 'https://www.amazon.com/mc',
    aliases: ['prime video', 'amazon'],
    cancelSteps: [
      'Open Prime Membership in your Amazon account.',
      'Choose Manage membership › End membership and follow the steps.',
    ],
  ),
  CatalogService(
    id: 'disney-plus',
    name: 'Disney+',
    category: SubscriptionCategory.streaming,
    website: 'https://www.disneyplus.com',
    manageUrl: 'https://www.disneyplus.com/account',
    aliases: ['disney plus', 'disneyplus'],
    cancelSteps: [
      'Open your Disney+ account page.',
      'Select your subscription and choose Cancel subscription.',
    ],
  ),
  CatalogService(
    id: 'microsoft-365',
    name: 'Microsoft 365',
    category: SubscriptionCategory.productivity,
    website: 'https://www.microsoft.com/microsoft-365',
    manageUrl: 'https://account.microsoft.com/services',
    aliases: ['office 365', 'microsoft'],
    cancelSteps: [
      'Open Services & subscriptions in your Microsoft account.',
      'Find the subscription and choose Manage › Cancel subscription.',
    ],
  ),
  CatalogService(
    id: 'xbox-game-pass',
    name: 'Xbox Game Pass',
    category: SubscriptionCategory.gaming,
    website: 'https://www.xbox.com',
    manageUrl: 'https://account.microsoft.com/services',
    aliases: ['game pass', 'xbox'],
    cancelSteps: [
      'Open Services & subscriptions in your Microsoft account.',
      'Find Game Pass and choose Manage › Cancel subscription.',
    ],
  ),
  CatalogService(
    id: 'adobe-creative-cloud',
    name: 'Adobe Creative Cloud',
    category: SubscriptionCategory.software,
    website: 'https://www.adobe.com',
    manageUrl: 'https://account.adobe.com/plans',
    aliases: ['adobe', 'creative cloud', 'photoshop', 'lightroom'],
    cancelSteps: [
      'Open Plans in your Adobe account.',
      'Choose Manage plan › Cancel your plan.',
      'Check for early-termination fees on annual plans before confirming.',
    ],
  ),
  CatalogService(
    id: 'github',
    name: 'GitHub',
    category: SubscriptionCategory.software,
    website: 'https://github.com',
    manageUrl: 'https://github.com/settings/billing',
    aliases: ['github pro', 'copilot'],
    cancelSteps: [
      'Open Settings › Billing and plans on GitHub.',
      'Choose the plan or add-on and downgrade or cancel it.',
    ],
  ),
  CatalogService(
    id: 'dropbox',
    name: 'Dropbox',
    category: SubscriptionCategory.cloud,
    website: 'https://www.dropbox.com',
    manageUrl: 'https://www.dropbox.com/account/plan',
    cancelSteps: [
      'Open the Plan tab in Dropbox account settings.',
      'Choose Cancel plan and follow the steps.',
    ],
  ),
  CatalogService(
    id: 'chatgpt-plus',
    name: 'ChatGPT Plus',
    category: SubscriptionCategory.productivity,
    website: 'https://chatgpt.com',
    aliases: ['chatgpt', 'openai'],
    cancelSteps: [
      'Sign in to ChatGPT on the web.',
      'Open Settings › Subscription (or Account) and choose Manage.',
      'Cancel the plan. If you subscribed in a mobile app store, cancel there.',
    ],
  ),
  CatalogService(
    id: 'notion',
    name: 'Notion',
    category: SubscriptionCategory.productivity,
    website: 'https://www.notion.so',
    cancelSteps: _webSteps,
  ),
  CatalogService(
    id: 'canva',
    name: 'Canva Pro',
    category: SubscriptionCategory.software,
    website: 'https://www.canva.com',
    aliases: ['canva'],
    cancelSteps: _webSteps,
  ),
  CatalogService(
    id: 'apple-icloud',
    name: 'iCloud+',
    category: SubscriptionCategory.cloud,
    website: 'https://www.apple.com/icloud/',
    aliases: ['icloud', 'apple'],
    cancelSteps: [
      'On an Apple device open Settings › your name › Subscriptions,',
      'or manage iCloud+ storage under iCloud settings, then cancel or downgrade.',
    ],
  ),
  CatalogService(
    id: 'linkedin-premium',
    name: 'LinkedIn Premium',
    category: SubscriptionCategory.productivity,
    website: 'https://www.linkedin.com',
    aliases: ['linkedin'],
    cancelSteps: _webSteps,
  ),
  CatalogService(
    id: 'duolingo',
    name: 'Duolingo Super',
    category: SubscriptionCategory.education,
    website: 'https://www.duolingo.com',
    aliases: ['duolingo'],
    cancelSteps: _webSteps,
  ),
  CatalogService(
    id: 'coursera',
    name: 'Coursera Plus',
    category: SubscriptionCategory.education,
    website: 'https://www.coursera.org',
    aliases: ['coursera'],
    cancelSteps: _webSteps,
  ),
  CatalogService(
    id: 'playstation-plus',
    name: 'PlayStation Plus',
    category: SubscriptionCategory.gaming,
    website: 'https://www.playstation.com',
    aliases: ['playstation', 'ps plus'],
    cancelSteps: _webSteps,
  ),
  CatalogService(
    id: 'google-play',
    name: 'Google Play subscription',
    category: SubscriptionCategory.other,
    website: 'https://play.google.com',
    manageUrl: 'https://play.google.com/store/account/subscriptions',
    aliases: ['google play'],
    cancelSteps: _playSteps,
  ),
];

CatalogService? catalogById(String? id) =>
    id == null ? null : serviceCatalog.where((s) => s.id == id).firstOrNull;

/// Best catalogue match for free text (receipt merchant, email sender).
CatalogService? matchCatalog(String text) {
  final t = normalizeServiceName(text);
  if (t.isEmpty) return null;
  CatalogService? best;
  var bestLen = 0;
  for (final s in serviceCatalog) {
    for (final n in [s.name, ...s.aliases]) {
      final k = normalizeServiceName(n);
      if (k.length >= 4 && t.contains(k) && k.length > bestLen) {
        best = s;
        bestLen = k.length;
      }
    }
  }
  return best;
}

/// Catalogue search for the service picker.
List<CatalogService> searchCatalog(String query) {
  final q = normalizeServiceName(query);
  if (q.isEmpty) return serviceCatalog;
  return serviceCatalog
      .where(
        (s) => [
          s.name,
          ...s.aliases,
        ].any((n) => normalizeServiceName(n).contains(q)),
      )
      .toList();
}
