import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../subscriptions/presentation/sub_routes.dart';
import 'add_sheet_items.dart';

/// One entry in the central Add sheet.
class AddSheetItem {
  const AddSheetItem({
    required this.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onSelected,
  });
  final Key key;
  final IconData icon;
  final String title;
  final String subtitle;
  final void Function(BuildContext context) onSelected;
}

/// Opens the central Add action sheet.
void showAddActionSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    // Scrollable so large text sizes never overflow the sheet.
    isScrollControlled: true,
    builder: (sheetContext) => Consumer(
      builder: (ctx, ref, _) {
        final c = OvColors.of(ctx);
        final items = [
          AddSheetItem(
            key: const Key('add-manual'),
            icon: Icons.edit_note,
            title: 'Add manually',
            subtitle: 'Subscription, bill or free trial',
            onSelected: (c) => c.push(SubRoutes.create),
          ),
          ...addSheetExtraItems(ctx, ref),
        ];
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpace.gutter,
                    0,
                    OvSpace.gutter,
                    OvSpace.sm,
                  ),
                  child: Text(
                    'ADD',
                    style: OvType.label(c.textPrimary, size: 13),
                  ),
                ),
                for (final item in items)
                  ListTile(
                    key: item.key,
                    minTileHeight: 64,
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: c.border),
                      ),
                      child: Icon(item.icon, color: c.textPrimary),
                    ),
                    title: Text(item.title),
                    subtitle: Text(
                      item.subtitle,
                      style: TextStyle(color: c.textSecondary),
                    ),
                    trailing: Icon(Icons.chevron_right, color: c.textSecondary),
                    onTap: () {
                      final router = GoRouter.of(context);
                      Navigator.of(sheetContext).pop();
                      item.onSelected(
                        router.routerDelegate.navigatorKey.currentContext ??
                            context,
                      );
                    },
                  ),
                const SizedBox(height: OvSpace.md),
              ],
            ),
          ),
        );
      },
    ),
  );
}
