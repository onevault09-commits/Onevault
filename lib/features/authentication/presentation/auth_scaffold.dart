import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';

/// Shared layout for the email auth screens: back, wordmark, a dot-matrix
/// headline, a short description and the form.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.headline,
    required this.description,
    required this.children,
    this.step,
  });

  final String headline;
  final String description;
  final List<Widget> children;

  /// Optional step label ("02") echoing the welcome indicator.
  final String? step;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: Navigator.of(context).canPop()
            ? IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null,
        title: const OvWordmark(size: 20),
        actions: [
          if (step != null)
            Padding(
              padding: const EdgeInsets.only(right: OvSpace.gutter),
              child: Center(
                child: Text(
                  step!,
                  style: OvType.mono(c.textSecondary, size: 12),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            OvSpace.gutter,
            OvSpace.lg,
            OvSpace.gutter,
            OvSpace.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  headline.toUpperCase(),
                  style: OvType.wordmark(
                    c.textPrimary,
                    size: 30,
                  ).copyWith(height: 1.15),
                ),
              ),
              const SizedBox(height: OvSpace.md),
              Text(
                description,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: OvSpace.xxl),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// Form validators shared by auth screens.
abstract final class AuthValidators {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static String? email(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Enter your email address.';
    if (!_email.hasMatch(s)) return 'Enter a valid email address.';
    return null;
  }

  static String? loginPassword(String? v) =>
      (v == null || v.isEmpty) ? 'Enter your password.' : null;

  static String? newPassword(String? v) {
    final s = v ?? '';
    if (s.length < 8) return 'Use at least 8 characters.';
    if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) {
      return 'Include at least one letter and one number.';
    }
    return null;
  }

  static String? name(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Enter your name.';
    if (s.length > 80) return 'Use 80 characters or fewer.';
    return null;
  }
}
