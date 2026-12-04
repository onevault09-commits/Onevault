import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../application/ledger_providers.dart';
import '../domain/subscription.dart';
import 'sub_routes.dart';

IconData categoryIcon(SubscriptionCategory c) => switch (c) {
  SubscriptionCategory.streaming => Icons.live_tv_outlined,
  SubscriptionCategory.music => Icons.graphic_eq,
  SubscriptionCategory.software => Icons.code,
  SubscriptionCategory.cloud => Icons.cloud_outlined,
  SubscriptionCategory.gaming => Icons.sports_esports_outlined,
  SubscriptionCategory.education => Icons.school_outlined,
  SubscriptionCategory.productivity => Icons.task_alt,
  SubscriptionCategory.telecom => Icons.cell_tower,
  SubscriptionCategory.shopping => Icons.shopping_bag_outlined,
  SubscriptionCategory.fitness => Icons.fitness_center,
  SubscriptionCategory.other => Icons.category_outlined,
};

/// Categories with counts; tapping filters the ledger.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final subs =
        ref.watch(subscriptionsProvider).value ?? const <Subscription>[];
    int count(SubscriptionCategory cat) =>
        subs.where((s) => s.category == cat && !s.archived).length;
    return OvSubpageScaffold(
      title: 'Categories',
      body: ListView(
        padding: const EdgeInsets.all(OvSpace.gutter),
        children: [
          Text(
            'Categories are fixed so insights stay comparable. Change a '
            'subscription’s category from its edit screen.',
            style: TextStyle(color: c.textSecondary, fontSize: 14),
          ),
          const SizedBox(height: OvSpace.lg),
          OvGroup(
            children: [
              for (final cat in SubscriptionCategory.values)
                OvRow(
                  icon: categoryIcon(cat),
                  title: cat.label,
                  subtitle: '${count(cat)} tracked',
                  onTap: () {
                    ref.read(ledgerFilterProvider.notifier)
                      ..reset()
                      ..setCategory(cat);
                    context.push(SubRoutes.list);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
