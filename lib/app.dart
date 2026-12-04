import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/routing/app_router.dart';
import 'core/theme/ov_theme.dart';
import 'features/authentication/application/auth_providers.dart';
import 'features/gmail/application/gmail_controller.dart';
import 'features/receipts/application/lost_capture_recovery.dart';
import 'features/receipts/presentation/receipt_routes.dart';
import 'features/reminders/application/reminder_sync.dart';
import 'features/settings/application/theme_controller.dart';
import 'features/subscriptions/application/ledger_providers.dart';
import 'features/subscriptions/presentation/sub_routes.dart';

class OneVaultApp extends ConsumerStatefulWidget {
  const OneVaultApp({super.key});

  @override
  ConsumerState<OneVaultApp> createState() => _OneVaultAppState();
}

/// Root messenger so app-level notices (e.g. photo recovery) can be shown
/// regardless of the current route.
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

class _OneVaultAppState extends ConsumerState<OneVaultApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    unawaited(_initNotifications());
    // Recover a receipt photo lost if Android closed OneVault while the
    // camera app was open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(lostCaptureRecoveryProvider.notifier).check());
    });
  }

  void _onRecovery(RecoveryEvent? event) {
    switch (event) {
      case null:
        return;
      case RecoveryReady(:final import):
        ref.read(lostCaptureRecoveryProvider.notifier).consumed();
        rootMessengerKey.currentState?.showSnackBar(
          const SnackBar(
            content: Text(
              'Recovered your last receipt photo. Review it before saving.',
            ),
          ),
        );
        unawaited(
          ref.read(routerProvider).push(ReceiptRoutes.review, extra: import),
        );
      case RecoveryFailed(:final message):
        ref.read(lostCaptureRecoveryProvider.notifier).consumed();
        rootMessengerKey.currentState?.showSnackBar(
          SnackBar(content: Text(message)),
        );
    }
  }

  Future<void> _initNotifications() async {
    final gateway = ref.read(notificationGatewayProvider);
    try {
      await gateway.initialize(onTap: _openFromNotification);
      _openFromNotification(await gateway.launchPayload());
    } catch (_) {
      // Notifications unavailable (e.g. tests); reminders degrade gracefully.
    }
  }

  void _openFromNotification(String? subscriptionId) {
    if (subscriptionId == null || subscriptionId.isEmpty) return;
    ref.read(routerProvider).push(SubRoutes.detail(subscriptionId));
  }

  Future<void> _onResume() async {
    // The date may have changed and the user may have changed time zone.
    ref.invalidate(todayProvider);
    ref.invalidate(notificationPermissionProvider);
    final changed = await refreshLocalTimeZone();
    await ref.read(reminderSyncProvider).sync(force: changed);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(reminderCoordinatorProvider);
    // Keep the Gmail controller alive so it revokes access on sign-out even
    // if the Gmail screen was never opened in this session.
    ref.listen(gmailControllerProvider, (_, _) {});
    ref.listen(sessionStatusProvider, (_, status) {
      unawaited(
        ref.read(lostCaptureRecoveryProvider.notifier).onSession(status),
      );
    });
    ref.listen(lostCaptureRecoveryProvider, (_, event) => _onRecovery(event));
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'OneVault',
      debugShowCheckedModeBanner: false,
      theme: buildOvTheme(Brightness.light),
      darkTheme: buildOvTheme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: router,
      scaffoldMessengerKey: rootMessengerKey,
      builder: (context, child) => largeTextAdjustments(context, child!),
    );
  }
}
