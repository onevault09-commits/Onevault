import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_controls.dart';
import '../application/receipt_import.dart';
import '../domain/receipt.dart';
import 'receipt_routes.dart';

/// Picks a receipt from [source], reads it on-device and opens the review
/// screen. Nothing is saved until the user confirms there.
///
/// Uses the app-wide provider container (not a widget's ref), so it is safe
/// to call after the widget that started it (e.g. the Add sheet) is gone.
Future<void> startReceiptImport(
  BuildContext context,
  ReceiptSource source,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final actions = container.read(receiptActionsProvider);
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final c = OvColors.of(context);
  PickedReceipt? picked;
  try {
    picked = await actions.pick(source);
  } on AppException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return;
  }
  if (picked == null || !context.mounted) return;

  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: Dialog(
        child: Padding(
          padding: const EdgeInsets.all(OvSpace.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const OvDotsLoader(),
              const SizedBox(height: OvSpace.lg),
              Text(
                'Reading receipt on this phone…',
                style: OvType.mono(c.textSecondary, size: 13),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    ),
  );
  try {
    final result = await actions.process(picked);
    navigator.pop();
    await router.push(ReceiptRoutes.review, extra: result);
  } on AppException catch (e) {
    navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (e) {
    navigator.pop();
    messenger.showSnackBar(
      const SnackBar(content: Text('This file could not be processed.')),
    );
  }
}
