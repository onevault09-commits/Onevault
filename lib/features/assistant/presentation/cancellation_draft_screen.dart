import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../authentication/application/auth_providers.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../application/assistant_controller.dart';
import '../data/ai_client.dart';
import '../domain/cancellation.dart';
import 'cancellation_section.dart';

/// Editable cancellation email, opened in the user's own email app.
class CancellationDraftScreen extends ConsumerStatefulWidget {
  const CancellationDraftScreen({super.key, required this.subscriptionId});
  final String subscriptionId;

  @override
  ConsumerState<CancellationDraftScreen> createState() =>
      _CancellationDraftScreenState();
}

class _CancellationDraftScreenState
    extends ConsumerState<CancellationDraftScreen> {
  TextEditingController? _to;
  TextEditingController? _subject;
  TextEditingController? _body;
  bool _improving = false;
  bool _aiEdited = false;

  @override
  void dispose() {
    _to?.dispose();
    _subject?.dispose();
    _body?.dispose();
    super.dispose();
  }

  void _init() {
    if (_body != null) return;
    final s = ref.read(subscriptionByIdProvider(widget.subscriptionId));
    final profile = ref.read(profileProvider).value;
    if (s == null) return;
    final draft = CancellationDraft.build(
      s,
      customerName: profile?.displayName ?? '',
      accountEmail: profile?.email ?? '',
      to: CancellationGuide.forSubscription(s).supportEmail,
    );
    _to = TextEditingController(text: draft.to);
    _subject = TextEditingController(text: draft.subject);
    _body = TextEditingController(text: draft.body);
  }

  CancellationDraft get _draft => CancellationDraft(
    to: _to!.text,
    subject: _subject!.text,
    body: _body!.text,
  );

  Future<void> _improve() async {
    setState(() => _improving = true);
    try {
      final text = await ref
          .read(aiToolsProvider)
          .improveCancellationEmail(_body!.text);
      _body!.text = text;
      setState(() => _aiEdited = true);
    } on AiException catch (e) {
      if (mounted) showOvSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _improving = false);
    }
  }

  Future<void> _open() async {
    final ok = await ref.read(urlOpenerProvider)(_draft.mailtoUri());
    if (!mounted) return;
    showOvSnack(
      context,
      ok
          ? 'Your email app opened with the draft. OneVault has not sent anything.'
          : 'No email app could be opened. Copy the text instead.',
      error: !ok,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    _init();
    if (_body == null) {
      return const OvSubpageScaffold(
        title: 'Cancellation email',
        body: OvLoadingView(),
      );
    }
    final ai = ref.watch(aiEnabledProvider);
    return OvSubpageScaffold(
      title: 'Cancellation email',
      bottom: OvPrimaryButton(
        key: const Key('draft-open-mail'),
        label: 'Open in email app',
        icon: Icons.mail_outline,
        onPressed: _open,
      ),
      body: ListView(
        padding: const EdgeInsets.all(OvSpace.gutter),
        children: [
          Text(
            'Edit anything before sending. Your email app opens with this draft; '
            'OneVault never sends email and cannot cancel for you.',
            style: TextStyle(color: c.textSecondary, fontSize: 13.5),
          ),
          const SizedBox(height: OvSpace.lg),
          TextField(
            key: const Key('draft-to'),
            controller: _to,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'To',
              helperText:
                  'Use the support address from the provider’s website.',
            ),
          ),
          const SizedBox(height: OvSpace.md),
          TextField(
            key: const Key('draft-subject'),
            controller: _subject,
            decoration: const InputDecoration(labelText: 'Subject'),
          ),
          const SizedBox(height: OvSpace.md),
          TextField(
            key: const Key('draft-body'),
            controller: _body,
            minLines: 8,
            maxLines: 20,
            decoration: const InputDecoration(
              labelText: 'Message',
              alignLabelWithHint: true,
            ),
          ),
          if (_aiEdited)
            Padding(
              padding: const EdgeInsets.only(top: OvSpace.sm),
              child: Text(
                'AI-EDITED · CHECK EVERY DETAIL BEFORE SENDING',
                style: OvType.label(c.accentText, size: 10),
              ),
            ),
          if (ai) ...[
            const SizedBox(height: OvSpace.md),
            OvSecondaryButton(
              key: const Key('draft-improve-ai'),
              label: _improving ? 'Improving…' : 'Improve with AI',
              onPressed: _improving ? null : _improve,
            ),
          ],
        ],
      ),
    );
  }
}
