import 'package:go_router/go_router.dart';

import '../../features/analytics/presentation/report_routes.dart';
import '../../features/assistant/presentation/ai_settings_screen.dart';
import '../../features/assistant/presentation/assistant_routes.dart';
import '../../features/assistant/presentation/assistant_screen.dart';
import '../../features/assistant/presentation/cancellation_draft_screen.dart';
import '../../features/settings/presentation/delete_account_screen.dart';
import '../../features/settings/presentation/settings_extra_rows.dart';
import '../../features/analytics/presentation/report_screen.dart';
import '../../features/gmail/presentation/gmail_connect_screen.dart';
import '../../features/gmail/presentation/gmail_review_screen.dart';
import '../../features/gmail/presentation/gmail_routes.dart';
import '../../features/receipts/application/receipt_import.dart';
import '../../features/receipts/presentation/receipt_detail_screen.dart';
import '../../features/receipts/presentation/receipt_review_screen.dart';
import '../../features/receipts/presentation/receipt_routes.dart';
import '../../features/reminders/presentation/notification_settings_screen.dart';
import '../../features/subscriptions/domain/subscription_draft.dart';
import '../../features/subscriptions/presentation/archived_screen.dart';
import '../../features/subscriptions/presentation/categories_screen.dart';
import '../../features/subscriptions/presentation/edit_route.dart';
import '../../features/subscriptions/presentation/sub_routes.dart';
import '../../features/subscriptions/presentation/subscription_detail_screen.dart';
import '../../features/subscriptions/presentation/subscription_form_screen.dart';
import '../../features/subscriptions/presentation/subscriptions_list_screen.dart';

/// Full-screen routes contributed by features (pushed above the shell).
final List<RouteBase> featureRoutes = [
  GoRoute(path: ReportRoutes.monthly, builder: (_, _) => const ReportScreen()),
  GoRoute(
    path: AssistantRoutes.chat,
    builder: (_, _) => const AssistantScreen(),
  ),
  GoRoute(
    path: AssistantRoutes.settings,
    builder: (_, _) => const AiSettingsScreen(),
  ),
  GoRoute(
    path: SettingsRoutes.deleteAccount,
    builder: (_, _) => const DeleteAccountScreen(),
  ),

  GoRoute(
    path: SubRoutes.list,
    builder: (_, s) => SubscriptionsListScreen(focusSearch: s.extra == true),
    routes: [
      GoRoute(
        path: 'new',
        builder: (_, s) =>
            SubscriptionFormScreen(draft: s.extra as SubscriptionDraft?),
      ),
      GoRoute(
        path: ':id',
        builder: (_, s) =>
            SubscriptionDetailScreen(id: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (_, s) =>
                EditSubscriptionRoute(id: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'cancel',
            builder: (_, s) => CancellationDraftScreen(
              subscriptionId: s.pathParameters['id']!,
            ),
          ),
        ],
      ),
    ],
  ),
  GoRoute(path: SubRoutes.archived, builder: (_, _) => const ArchivedScreen()),
  GoRoute(
    path: SubRoutes.categories,
    builder: (_, _) => const CategoriesScreen(),
  ),
  GoRoute(
    path: GmailRoutes.connect,
    builder: (_, _) => const GmailConnectScreen(),
  ),
  GoRoute(
    path: GmailRoutes.review,
    builder: (_, _) => const GmailReviewScreen(),
  ),
  GoRoute(
    path: ReceiptRoutes.review,
    builder: (_, s) => ReceiptReviewScreen(import: s.extra! as ReceiptImport),
  ),
  GoRoute(
    path: '/receipt/:id',
    builder: (_, s) => ReceiptDetailScreen(id: s.pathParameters['id']!),
  ),
  GoRoute(
    path: SubRoutes.notifications,
    builder: (_, _) => const NotificationSettingsScreen(),
  ),
];
