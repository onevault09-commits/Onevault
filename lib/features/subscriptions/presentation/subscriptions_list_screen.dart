import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/ledger_error_view.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../authentication/application/auth_providers.dart';
import '../../settings/domain/user_profile.dart';
import '../../settings/presentation/preference_pickers.dart';
import '../application/ledger_providers.dart';
import '../domain/subscription.dart';
import 'sub_routes.dart';
import 'widgets/subscription_tile.dart';

/// Full ledger with search, status/category filters and sorting.
class SubscriptionsListScreen extends ConsumerStatefulWidget {
  const SubscriptionsListScreen({super.key, this.focusSearch = false});

  final bool focusSearch;

  @override
  ConsumerState<SubscriptionsListScreen> createState() =>
      _SubscriptionsListScreenState();
}

class _SubscriptionsListScreenState
    extends ConsumerState<SubscriptionsListScreen> {
  late final TextEditingController _search = TextEditingController(
    text: ref.read(ledgerFilterProvider).query,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final filter = ref.watch(ledgerFilterProvider);
    final ctrl = ref.read(ledgerFilterProvider.notifier);
    final list = ref.watch(filteredSubscriptionsProvider);
    final today = ref.watch(todayProvider);
    final compact =
        ref.watch(profileProvider).value?.defaultView == DefaultView.compact;
    final statuses = <SubscriptionStatus?>[null, ...SubscriptionStatus.values];

    return OvSubpageScaffold(
      title: 'Subscriptions',
      actions: [
        PopupMenuButton<LedgerSort>(
          tooltip: 'Sort',
          icon: const Icon(Icons.sort),
          initialValue: filter.sort,
          onSelected: ctrl.setSort,
          itemBuilder: (_) => [
            for (final s in LedgerSort.values)
              PopupMenuItem(value: s, child: Text(s.label)),
          ],
        ),
        IconButton(
          tooltip: 'Add subscription',
          icon: const Icon(Icons.add),
          onPressed: () => context.push(SubRoutes.create),
        ),
      ],
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpace.gutter,
              OvSpace.sm,
              OvSpace.sm,
              OvSpace.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('ledger-search'),
                    controller: _search,
                    autofocus: widget.focusSearch,
                    decoration: InputDecoration(
                      hintText: 'Search subscriptions…',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _search.clear();
                                ctrl.setQuery('');
                                setState(() {});
                              },
                            ),
                    ),
                    onChanged: (v) {
                      ctrl.setQuery(v);
                      setState(() {});
                    },
                  ),
                ),
                IconButton(
                  tooltip: 'Filter by category',
                  icon: Icon(
                    Icons.tune,
                    color: filter.category != null ? c.accent : c.textPrimary,
                  ),
                  onPressed: () async {
                    final v = await pickOption<SubscriptionCategory?>(
                      context,
                      title: 'Category',
                      options: [null, ...SubscriptionCategory.values],
                      current: filter.category,
                      labelOf: (x) => x?.label ?? 'All categories',
                    );
                    if (context.mounted) ctrl.setCategory(v);
                  },
                ),
              ],
            ),
          ),
          OvPillTabs<SubscriptionStatus?>(
            options: statuses,
            selected: filter.status,
            labelOf: (s) => s?.label ?? 'All',
            onSelected: ctrl.setStatus,
          ),
          if (filter.category != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpace.gutter,
                OvSpace.sm,
                OvSpace.gutter,
                0,
              ),
              child: Row(
                children: [
                  Text(
                    'Category: ${filter.category!.label}',
                    style: OvType.mono(c.textSecondary, size: 12.5),
                  ),
                  TextButton(
                    onPressed: () => ctrl.setCategory(null),
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: OvSpace.sm),
          Expanded(
            child: list.when(
              loading: () => const OvLoadingView(),
              error: (e, _) => LedgerErrorView(
                error: e,
                onRetry: () => ref.invalidate(subscriptionsProvider),
              ),
              data: (items) => items.isEmpty
                  ? SingleChildScrollView(
                      child: OvMessageView(
                        icon: filter.isFiltering
                            ? Icons.search_off
                            : Icons.subscriptions_outlined,
                        title: filter.isFiltering
                            ? 'No matches'
                            : 'No subscriptions yet',
                        body: filter.isFiltering
                            ? 'Try a different search or filter.'
                            : null,
                        actionLabel: filter.isFiltering
                            ? 'Clear filters'
                            : 'Add subscription',
                        onAction: filter.isFiltering
                            ? () {
                                _search.clear();
                                ctrl.reset();
                              }
                            : () => context.push(SubRoutes.create),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(
                        OvSpace.gutter,
                        0,
                        OvSpace.gutter,
                        OvSpace.xxl,
                      ),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: OvSpace.sm),
                      itemBuilder: (_, i) => SubscriptionTile(
                        subscription: items[i],
                        today: today,
                        compact: compact,
                        onTap: () =>
                            context.push(SubRoutes.detail(items[i].id)),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
