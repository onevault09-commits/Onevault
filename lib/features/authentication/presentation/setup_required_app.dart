import 'package:material_ui/material_ui.dart';

import '../../../core/errors/setup_issue.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/setup_help_panel.dart';

/// Shown instead of the app when Firebase cannot be initialised. It does
/// not offer any way around authentication: it only explains what the
/// project owner must configure.
class SetupRequiredApp extends StatelessWidget {
  const SetupRequiredApp({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'OneVault',
    debugShowCheckedModeBanner: false,
    theme: buildOvTheme(Brightness.light),
    darkTheme: buildOvTheme(Brightness.dark),
    themeMode: ThemeMode.dark,
    home: Builder(
      builder: (context) {
        final c = OvColors.of(context);
        return Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(OvSpace.gutter),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: OvSpace.xl),
                  const FittedWordmark(size: 28),
                  const SizedBox(height: OvSpace.sm),
                  Text(
                    'SUBSCRIPTIONS UNDER CONTROL',
                    style: OvType.label(c.textSecondary, size: 11),
                  ),
                  const SizedBox(height: OvSpace.xxxl),
                  SetupHelpPanel(
                    issue: SetupIssue.firebaseNotInitialized,
                    detail: SetupIssue.detailOf(error),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
