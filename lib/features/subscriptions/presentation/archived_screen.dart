import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_controls.dart';
import '../application/ledger_providers.dart';
import 'sub_routes.dart';
import 'widgets/subscription_tile.dart';

class ArchivedScreen extends ConsumerWidget {
  const ArchivedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final subs = ref.watch(subscriptionsProvider);
    return OvSubpageScaffold(
      title: 'Archived',
      body: subs.when(
        loading: () => const OvLoadingView(),
        error: (e, _) => const OvMessageView(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load',
          isError: true,
        ),
        data: (all) {
          final archived = all.where((s) => s.archived).toList()
            ..sort(
              (a, b) => a.serviceName.toLowerCase().compareTo(
                b.serviceName.toLowerCase(),
              ),
            );
          if (archived.isEmpty) {
            return const Center(
              child: OvMessageView(
                icon: Icons.archive_outlined,
                title: 'Nothing archived',
                body:
                    'Archive cancelled subscriptions to keep their history '
                    'without cluttering your lists.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(OvSpace.gutter),
            itemCount: archived.length,
            separatorBuilder: (_, _) => const SizedBox(height: OvSpace.sm),
            itemBuilder: (_, i) => SubscriptionTile(
              subscription: archived[i],
              today: today,
              onTap: () => context.push(SubRoutes.detail(archived[i].id)),
            ),
          );
        },
      ),
    );
  }
}
