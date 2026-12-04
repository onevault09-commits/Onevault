import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../assistant/presentation/cancellation_section.dart';
import '../domain/subscription.dart';

/// Sections other features add to the subscription detail screen.
List<Widget> detailExtraSections(
  BuildContext context,
  WidgetRef ref,
  Subscription s,
) => [
  if (s.status != SubscriptionStatus.cancelled)
    CancellationSection(subscription: s),
];
