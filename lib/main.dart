import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'bootstrap.dart';
import 'features/authentication/presentation/setup_required_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  final List<Override> overrides;
  try {
    overrides = await bootstrap();
  } on FirebaseInitFailure catch (e) {
    // Explain the missing configuration instead of a blank launch screen.
    runApp(SetupRequiredApp(error: e.cause));
    return;
  }
  runApp(ProviderScope(overrides: overrides, child: const OneVaultApp()));
}
