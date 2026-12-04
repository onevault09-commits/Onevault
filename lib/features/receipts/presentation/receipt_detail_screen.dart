import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../../subscriptions/presentation/sub_routes.dart';
import '../application/receipt_import.dart';
import '../domain/receipt.dart';
import 'receipt_preview.dart';

class ReceiptDetailScreen extends ConsumerWidget {
  const ReceiptDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = OvColors.of(context);
    final all = ref.watch(receiptsProvider);
    final r = all.value?.where((x) => x.id == id).firstOrNull;
    if (r == null) {
      return OvSubpageScaffold(
        title: 'Receipt',
        body: all.isLoading
            ? const OvLoadingView()
            : const Center(
                child: OvMessageView(
                  icon: Icons.search_off,
                  title: 'Receipt not found',
                ),
              ),
      );
    }
    final linked = r.subscriptionId == null
        ? null
        : ref.watch(subscriptionByIdProvider(r.subscriptionId!));
    Widget fact(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: c.textSecondary, fontSize: 14),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: OvType.mono(c.textPrimary, size: 13.5),
            ),
          ),
        ],
      ),
    );
    return OvSubpageScaffold(
      title: 'Receipt',
      body: ListView(
        padding: const EdgeInsets.all(OvSpace.gutter),
        children: [
          ReceiptPreview(localFile: r.localFile, type: null, height: 240),
          const SizedBox(height: OvSpace.lg),
          OvCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.merchant,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (r.money != null) ...[
                  const SizedBox(height: OvSpace.sm),
                  Text(
                    format(r.money!, forceDecimals: true),
                    style: OvType.displayFigure(c.textPrimary, size: 30),
                  ),
                ],
                const SizedBox(height: OvSpace.md),
                fact('Date', r.date.display()),
                fact('Type', r.kind.label),
                if (r.category != null) fact('Category', r.category!.label),
                if ((r.plan ?? '').isNotEmpty) fact('Plan', r.plan!),
                fact('Source', switch (r.source) {
                  ReceiptSource.camera => 'Camera scan',
                  ReceiptSource.gallery => 'Photo',
                  ReceiptSource.pdf => 'PDF',
                  ReceiptSource.gmail => 'Gmail',
                  ReceiptSource.manual => 'Manual',
                }),
              ],
            ),
          ),
          if (linked != null) ...[
            const OvSectionLabel(
              'Linked subscription',
              padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
            ),
            OvGroup(
              children: [
                OvRow(
                  icon: Icons.link,
                  title: linked.serviceName,
                  subtitle: '${format(linked.price)} / ${linked.interval.per}',
                  onTap: () => context.push(SubRoutes.detail(linked.id)),
                ),
              ],
            ),
          ],
          const SizedBox(height: OvSpace.xl),
          OvSecondaryButton(
            key: const Key('receipt-delete'),
            label: 'Delete receipt',
            icon: Icons.delete_outline,
            destructive: true,
            onPressed: () async {
              final ok = await confirmOv(
                context,
                title: 'Delete receipt?',
                message:
                    'The receipt and its file on this phone will be removed. '
                    'Linked subscriptions are not changed.',
                confirmLabel: 'Delete',
                destructive: true,
              );
              if (!ok || !context.mounted) return;
              final router = GoRouter.of(context);
              try {
                await ref.read(receiptActionsProvider).delete(r);
                router.pop();
              } on AppException catch (e) {
                if (context.mounted) {
                  showOvSnack(context, e.message, error: true);
                }
              }
            },
          ),
        ],
      ),
    );
  }
}
