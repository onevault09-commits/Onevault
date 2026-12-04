import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../domain/service_catalog.dart';

/// Result of the service picker: a catalogue entry or a custom name.
class PickedService {
  const PickedService.catalog(CatalogService this.service) : customName = null;
  const PickedService.custom(String this.customName) : service = null;
  final CatalogService? service;
  final String? customName;
}

Future<PickedService?> pickService(BuildContext context) =>
    showModalBottomSheet<PickedService>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const _ServicePickerSheet(),
    );

class _ServicePickerSheet extends StatefulWidget {
  const _ServicePickerSheet();

  @override
  State<_ServicePickerSheet> createState() => _ServicePickerSheetState();
}

class _ServicePickerSheetState extends State<_ServicePickerSheet> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final results = searchCatalog(_q.text);
    final custom = _q.text.trim();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpace.gutter,
                0,
                OvSpace.gutter,
                OvSpace.md,
              ),
              child: TextField(
                key: const Key('service-search'),
                controller: _q,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'Search or type a service name',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (v) {
                  if (v.trim().isNotEmpty) {
                    Navigator.of(context).pop(PickedService.custom(v.trim()));
                  }
                },
              ),
            ),
            Expanded(
              child: ListView(
                controller: scroll,
                children: [
                  if (custom.isNotEmpty)
                    ListTile(
                      key: const Key('service-custom'),
                      minTileHeight: 60,
                      leading: OvMonogram(text: custom, size: 40),
                      title: Text('Use “$custom”'),
                      subtitle: Text(
                        'Custom service',
                        style: TextStyle(color: c.textSecondary),
                      ),
                      onTap: () =>
                          Navigator.of(context)
                              .pop(PickedService.custom(custom)),
                    ),
                  for (final s in results)
                    ListTile(
                      minTileHeight: 60,
                      leading: OvMonogram(text: s.name, size: 40),
                      title: Text(s.name),
                      subtitle: Text(
                        s.category.label,
                        style: OvType.mono(c.textSecondary, size: 12),
                      ),
                      onTap: () =>
                          Navigator.of(context).pop(PickedService.catalog(s)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
