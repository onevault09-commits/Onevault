import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../application/assistant_controller.dart';
import 'assistant_routes.dart';

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  static const suggestions = [
    'Explain my spending',
    'Which subscriptions renew this week?',
    'Where could I save money?',
    'Which free trials end soon?',
  ];

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final q = (text ?? _input.text).trim();
    if (q.isEmpty) return;
    _input.clear();
    final ctrl = ref.read(assistantControllerProvider.notifier);
    if (q == AssistantScreen.suggestions.first) {
      ctrl.explainSpending();
    } else {
      ctrl.ask(q);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final state = ref.watch(assistantControllerProvider);
    final enabled = ref.watch(aiEnabledProvider);
    return OvSubpageScaffold(
      title: 'Assistant',
      actions: [
        IconButton(
          tooltip: 'AI privacy settings',
          icon: const Icon(Icons.tune),
          onPressed: () => context.push(AssistantRoutes.settings),
        ),
      ],
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(OvSpace.gutter),
              children: [
                if (!enabled)
                  OvCard(
                    key: const Key('assistant-off'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'The AI assistant is off. It is optional: turn it on to ask questions '
                          'about your subscriptions. You will see exactly what is shared first.',
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: OvSpace.md),
                        OvSecondaryButton(
                          label: 'Review and turn on',
                          onPressed: () =>
                              context.push(AssistantRoutes.settings),
                        ),
                      ],
                    ),
                  ),
                if (enabled && state.messages.isEmpty) ...[
                  Text(
                    'Ask about your subscriptions. Answers use your ledger’s figures; the AI '
                    'can be wrong, so check important details.',
                    style: TextStyle(color: c.textSecondary, fontSize: 14),
                  ),
                  const SizedBox(height: OvSpace.lg),
                  Wrap(
                    spacing: OvSpace.sm,
                    runSpacing: OvSpace.sm,
                    children: [
                      for (final s in AssistantScreen.suggestions)
                        // Wraps at large text sizes (a chip label cannot).
                        OutlinedButton(
                          key: Key('suggestion-$s'),
                          onPressed: () => _send(s),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.textPrimary,
                            side: BorderSide(color: c.border),
                            minimumSize: const Size(48, 44),
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpace.md,
                              vertical: OvSpace.sm,
                            ),
                            shape: const RoundedRectangleBorder(
                              borderRadius: OvRadius.lgAll,
                            ),
                          ),
                          child: Text(s, style: const TextStyle(fontSize: 14)),
                        ),
                    ],
                  ),
                ],
                for (final m in state.messages) _Bubble(message: m),
                if (state.busy)
                  const Padding(
                    padding: EdgeInsets.all(OvSpace.lg),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OvDotsLoader(size: 6),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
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
                      key: const Key('assistant-input'),
                      controller: _input,
                      enabled: enabled && !state.busy,
                      maxLength: AssistantController.maxQuestionLength,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Ask about your subscriptions',
                        counterText: '',
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('assistant-send'),
                    tooltip: 'Send',
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: enabled && !state.busy ? _send : null,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final user = message.role == ChatRole.user;
    final notice = message.role == ChatRole.notice;
    return Align(
      alignment: user
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          margin: const EdgeInsets.only(bottom: OvSpace.md),
          padding: const EdgeInsets.all(OvSpace.md),
          decoration: BoxDecoration(
            color: user ? c.surfaceAlt : c.surface,
            borderRadius: OvRadius.mdAll,
            border: Border.all(color: notice ? c.accent : c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.role == ChatRole.assistant)
                Padding(
                  padding: const EdgeInsets.only(bottom: OvSpace.xs),
                  child: Text(
                    'AI-GENERATED · CHECK IMPORTANT DETAILS',
                    style: OvType.label(c.textSecondary, size: 9.5),
                  ),
                ),
              SelectableText(
                message.text,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 14.5,
                  height: 1.45,
                ),
              ),
              if (message.unverified.isNotEmpty) ...[
                const SizedBox(height: OvSpace.sm),
                OvUrgentText(
                  'Not in your ledger, treat as unverified: ${message.unverified.join(', ')}',
                  key: const Key('assistant-unverified'),
                  urgent: true,
                  align: TextAlign.start,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
