import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/ov_controls.dart';
import '../application/ledger_providers.dart';
import 'subscription_form_screen.dart';

/// Resolves the subscription before opening the edit form.
class EditSubscriptionRoute extends ConsumerWidget {
  const EditSubscriptionRoute({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(subscriptionByIdProvider(id));
    if (s == null) {
      return const OvSubpageScaffold(
        title: 'Edit subscription',
        body: OvLoadingView(),
      );
    }
    return SubscriptionFormScreen(key: ValueKey('edit-$id'), existing: s);
  }
}
