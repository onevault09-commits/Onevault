import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../gmail/presentation/gmail_add_item.dart';
import '../../assistant/presentation/assistant_routes.dart';

/// Header actions on Home contributed by other features.
List<Widget> homeHeaderActions(BuildContext context, WidgetRef ref) => [
  IconButton(
    key: const Key('home-assistant'),
    tooltip: 'Assistant',
    icon: const Icon(Icons.chat_bubble_outline, size: 25),
    onPressed: () => context.push(AssistantRoutes.chat),
  ),
];

/// Extra cards on Home (e.g. pending import reviews).
List<Widget> homeExtraCards(BuildContext context, WidgetRef ref) => [
  ...gmailHomeCards(context, ref),
];
