import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../settings/presentation/preference_pickers.dart';
import '../application/receipt_import.dart';
import '../domain/receipt.dart';
import '../domain/receipt_extraction.dart';
import '../domain/receipt_filters.dart';
import 'receipt_capture.dart';
import 'receipt_routes.dart';

class ReceiptsScreen extends ConsumerStatefulWidget {
  const ReceiptsScreen({super.key});

  @override
  ConsumerState<ReceiptsScreen> createState() => _ReceiptsScreenState();
}

class _ReceiptsScreenState extends ConsumerState<ReceiptsScreen> {
  ReceiptKind? _kind;
  ReceiptSort _sort = ReceiptSort.newest;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final receipts = ref.watch(receiptsProvider);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: receipts.when(
          loading: () => const OvLoadingView(),
          error: (e, _) => OvMessageView(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load receipts',
            isError: true,
            actionLabel: 'Retry',
            onAction: () => ref.invalidate(receiptsProvider),
          ),
          data: (all) {
            final list = filterReceipts(
              all,
              kind: _kind,
              query: _search.text,
              sort: _sort,
            );
            final groups = _sort == ReceiptSort.amount
                ? [(null, list)]
                : [for (final g in groupByMonth(list)) (g.$1, g.$2)];
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: OvPageHeader(
                    subtitle: 'Receipts',
                    actions: [
                      IconButton(
                        key: const Key('receipts-camera'),
                        tooltip: 'Scan a receipt',
                        icon: const Icon(Icons.photo_camera_outlined, size: 26),
                        onPressed: () =>
                            startReceiptImport(context, ReceiptSource.camera),
                      ),
                      IconButton(
                        key: const Key('receipts-upload'),
                        tooltip: 'Upload an image or PDF',
                        icon: const Icon(Icons.upload_file_outlined, size: 26),
                        onPressed: () =>
                            startReceiptImport(context, ReceiptSource.pdf),
                      ),
                    ],
                  ),
                ),
                SliverToBoxAdapter(
                  child: OvPillTabs<ReceiptKind?>(
                    options: const [null, ...ReceiptKind.values],
                    selected: _kind,
                    labelOf: (k) => k?.label ?? 'All',
                    onSelected: (k) => setState(() => _kind = k),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      OvSpace.gutter,
                      OvSpace.md,
                      OvSpace.sm,
                      0,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('receipts-search'),
                            controller: _search,
                            decoration: const InputDecoration(
                              hintText: 'Search receipts…',
                              prefixIcon: Icon(Icons.search),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Sort receipts',
                          icon: const Icon(Icons.tune),
                          onPressed: () async {
                            final v = await pickOption<ReceiptSort>(
                              context,
                              title: 'Sort',
                              options: ReceiptSort.values,
                              current: _sort,
                              labelOf: (s) => switch (s) {
                                ReceiptSort.newest => 'Newest first',
                                ReceiptSort.oldest => 'Oldest first',
                                ReceiptSort.amount => 'Highest amount',
                              },
                            );
                            if (v != null) setState(() => _sort = v);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                if (list.isEmpty)
                  SliverToBoxAdapter(
                    child: OvMessageView(
                      icon: all.isEmpty
                          ? Icons.receipt_long_outlined
                          : Icons.search_off,
                      title: all.isEmpty ? 'No receipts yet' : 'No matches',
                      body: all.isEmpty
                          ? 'Scan a paper receipt or upload an image or PDF. Files stay on this phone.'
                          : 'Try another filter or search.',
                      actionLabel: all.isEmpty ? 'Scan a receipt' : null,
                      onAction: all.isEmpty
                          ? () => startReceiptImport(
                              context,
                              ReceiptSource.camera,
                            )
                          : null,
                    ),
                  ),
                for (final (month, items) in groups) ...[
                  if (month != null)
                    SliverToBoxAdapter(
                      child: OvSectionLabel(
                        month.long(),
                        padding: const EdgeInsets.fromLTRB(
                          OvSpace.gutter,
                          OvSpace.xl,
                          OvSpace.gutter,
                          OvSpace.sm,
                        ),
                      ),
                    ),
                  SliverList.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: OvSpace.sm),
                    itemBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpace.gutter,
                      ),
                      child: ReceiptTile(
                        receipt: items[i],
                        onTap: () =>
                            context.push(ReceiptRoutes.detail(items[i].id)),
                      ),
                    ),
                  ),
                ],
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: OvSpace.xxxl + MediaQuery.paddingOf(context).bottom,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class ReceiptTile extends StatelessWidget {
  const ReceiptTile({super.key, required this.receipt, required this.onTap});
  final Receipt receipt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final t = Theme.of(context).textTheme;
    final r = receipt;
    final amount = r.money == null
        ? '—'
        : format(r.money!, forceDecimals: true);
    final tag = r.category?.label ?? r.kind.label;
    return OvCard(
      onTap: onTap,
      semanticLabel: '${r.merchant}, $amount, ${r.date.display()}, $tag',
      child: ExcludeSemantics(
        child: Row(
          children: [
            OvMonogram(text: r.merchant, size: 52),
            const SizedBox(width: OvSpace.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.merchant, style: t.titleMedium),
                  if ((r.plan ?? '').isNotEmpty)
                    Text(
                      r.plan!,
                      style: OvType.mono(c.textSecondary, size: 12.5),
                    ),
                  const SizedBox(height: OvSpace.xs),
                  OvTag(tag),
                ],
              ),
            ),
            const SizedBox(width: OvSpace.sm),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    amount,
                    textAlign: TextAlign.end,
                    style: OvType.mono(
                      c.textPrimary,
                      size: 15,
                      weight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    r.date.display(),
                    style: OvType.mono(c.textSecondary, size: 12.5),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: c.textSecondary),
          ],
        ),
      ),
    );
  }
}
