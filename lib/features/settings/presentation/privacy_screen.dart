import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';

/// Plain-language terms and privacy summary shown in-app.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const sections = <(String, String)>[
    (
      'What OneVault is',
      'OneVault is a subscription tracker and management assistant. It is not '
          'a password manager or credential vault. Never store passwords, card '
          'numbers or other secrets in notes.',
    ),
    (
      'Data we store',
      'Your profile preferences and the subscriptions, receipts metadata and '
          'history you confirm are stored in Google Cloud Firestore under your '
          'account, protected by owner-only security rules.',
    ),
    (
      'Receipt files',
      'Photos and PDFs you import stay on this device. Only the details you '
          'review and confirm are saved to your account.',
    ),
    (
      'Gmail (optional)',
      'Gmail access is separate from sign-in, read-only, and only requested '
          'when you choose Connect Gmail in Settings. OneVault searches for '
          'receipt, renewal and trial emails, extracts minimal details in '
          'memory, and never stores raw messages or sends email.',
    ),
    (
      'AI assistant (optional)',
      'AI is off by default. When enabled, a minimised summary of your '
          'subscriptions (service names, plans, amounts, dates) and your '
          'question are sent to Google Gemini through Firebase AI Logic. '
          'Totals and dates are always calculated on your device.',
    ),
    (
      'Your control',
      'OneVault never cancels subscriptions or sends email on your behalf. '
          'You can export your data or permanently delete your account and '
          'all stored records from Settings at any time.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    return OvSubpageScaffold(
      title: 'Terms & privacy',
      body: ListView(
        padding: const EdgeInsets.all(OvSpace.gutter),
        children: [
          for (final (title, body) in sections) ...[
            OvSectionLabel(
              title,
              padding: const EdgeInsets.only(
                top: OvSpace.lg,
                bottom: OvSpace.sm,
              ),
            ),
            Text(body, style: t.bodyMedium?.copyWith(color: c.textSecondary)),
          ],
        ],
      ),
    );
  }
}
