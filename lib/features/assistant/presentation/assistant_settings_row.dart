import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/ov_surfaces.dart';
import '../../settings/domain/user_profile.dart';
import 'assistant_routes.dart';

Widget aiSettingsRow(BuildContext context, WidgetRef ref, UserProfile p) =>
    OvRow(
      key: const Key('settings-ai'),
      icon: Icons.chat_bubble_outline,
      title: 'AI assistant',
      subtitle: p.aiEnabled ? 'On · privacy controls' : 'Off · optional',
      onTap: () => context.push(AssistantRoutes.settings),
    );
