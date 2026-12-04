import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../settings/presentation/preference_pickers.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../../subscriptions/application/subscription_actions.dart';
import '../../subscriptions/domain/detection.dart';
import '../../subscriptions/domain/subscription.dart';
import '../../subscriptions/domain/subscription_draft.dart';
import '../../subscriptions/presentation/sub_routes.dart';
import '../../assistant/application/assistant_controller.dart';
import '../../assistant/data/ai_client.dart';
import '../application/receipt_import.dart';
import '../domain/draft_mapper.dart';
import '../domain/receipt.dart';
import '../domain/receipt_extraction.dart';
import 'receipt_capture.dart';
import 'receipt_preview.dart';

/// Editable review of an extracted receipt. Nothing is written until the
/// user taps Save receipt or confirms the subscription form.
class ReceiptReviewScreen extends ConsumerStatefulWidget {
  const ReceiptReviewScreen({super.key, required this.import});

  final ReceiptImport import;

  @override
  ConsumerState<ReceiptReviewScreen> createState() =>
      _ReceiptReviewScreenState();
}

class _ReceiptReviewScreenState extends ConsumerState<ReceiptReviewScreen> {
  late final ReceiptExtraction x = widget.import.extraction;
  late final _merchant = TextEditingController(text: x.merchant.value ?? '');
  late final _plan = TextEditingController(text: x.plan.value ?? '');
  late final _amount = TextEditingController(
    text: x.amountMinor.value == null
        ? ''
        : Money.toInput(
            x.amountMinor.value!,
            x.currency.value ?? ref.read(preferredCurrencyProvider),
          ),
  );
  late String _currency =
      x.currency.value ?? ref.read(preferredCurrencyProvider);
  late LocalDate _date = x.transactionDate.value ?? ref.read(todayProvider);
  late ReceiptKind _kind = x.kind;
  late SubscriptionCategory _category = x.category;
  final _touched = <DraftField>{};
  String? _linkedId;
  bool _linkDecided = false;
  bool _saved = false;
  bool _busy = false;
  bool _asking = false;
  bool _aiFilled = false;

  /// Optional AI reading of an ambiguous receipt. Values the AI suggests are
  /// verified against the receipt text and stay highlighted for review.
  Future<void> _askAi() async {
    setState(() => _asking = true);
    try {
      final s = await ref
          .read(aiToolsProvider)
          .interpretReceipt(widget.import.rawText);
      if (!mounted) return;
      if (s.isEmpty) {
        showOvSnack(
          context,
          'The AI could not read anything it could verify on this receipt.',
        );
        return;
      }
      setState(() {
        if (s.merchant != null && !_touched.contains(DraftField.serviceName)) {
          _merchant.text = s.merchant!;
        }
        if (s.amountMinor != null && !_touched.contains(DraftField.amount)) {
          if (s.currency != null) _currency = s.currency!;
          _amount.text = Money.toInput(s.amountMinor!, _currency);
        }
        if (s.date != null && !_touched.contains(DraftField.startDate)) {
          _date = s.date!;
        }
        _aiFilled = true;
      });
    } on AiException catch (e) {
      if (mounted) showOvSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  void dispose() {
    _merchant.dispose();
    _plan.dispose();
    _amount.dispose();
    super.dispose();
  }

  bool _flag(DraftField f, Extracted<Object> e) =>
      !_touched.contains(f) && !e.isCertain;

  int? get _minor => Money.parseMinor(_amount.text, _currency);

  Receipt _receipt({String? subscriptionId}) => Receipt(
    id: '',
    merchant: _merchant.text.trim(),
    plan: _plan.text.trim().isEmpty ? null : _plan.text.trim(),
    amountMinor: _minor,
    currency: _minor == null ? null : _currency,
    date: _date,
    kind: _kind,
    category: _category,
    subscriptionId: subscriptionId ?? _linkedId,
    source: widget.import.source,
    localFile: widget.import.localFile,
  );

  Future<bool> _confirmReceiptDuplicates(Receipt r) async {
    final dups = ref.read(receiptActionsProvider).duplicatesOf(r);
    if (dups.isEmpty) return true;
    return confirmOv(
      context,
      title: 'Receipt already saved?',
      message:
          'A receipt from ${r.merchant} for the same amount on '
          '${r.date.display()} is already in your history. Save another copy?',
      confirmLabel: 'Save anyway',
    );
  }

  String? _validate() {
    if (_merchant.text.trim().isEmpty) return 'Enter the merchant or service.';
    if (_amount.text.trim().isNotEmpty && _minor == null) {
      return 'Check the amount.';
    }
    return null;
  }

  Future<void> _saveReceipt() async {
    if (_busy) return;
    final problem = _validate();
    if (problem != null) {
      showOvSnack(context, problem, error: true);
      return;
    }
    final r = _receipt();
    if (!await _confirmReceiptDuplicates(r) || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(receiptActionsProvider).save(r);
      _saved = true;
      if (!mounted) return;
      showOvSnack(context, 'Receipt saved.');
      context.pop();
    } on AppException catch (e) {
      if (mounted) showOvSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Opens the subscription form pre-filled from this receipt. The receipt
  /// is saved (linked) only after the user confirms the subscription.
  Future<void> _createSubscription() async {
    final problem = _validate();
    if (problem != null) {
      showOvSnack(context, problem, error: true);
      return;
    }
    final base = draftFromExtraction(
      x,
      source: SubscriptionSource.receipt,
      fallbackCurrency: ref.read(preferredCurrencyProvider),
      today: ref.read(todayProvider),
    );
    final uncertain = {...base.uncertain}..removeAll(_touched);
    final missing = {...base.missing}..removeAll(_touched);
    final minor = _minor;
    if (minor == null) missing.add(DraftField.amount);
    final sub = base.subscription.copyWith(
      serviceName: _merchant.text.trim(),
      plan: _plan.text.trim(),
      amountMinor: minor ?? 0,
      currency: _currency,
      startDate: _date,
      firstBillingDate: base.subscription.isTrial
          ? (base.subscription.firstBillingDate.isBefore(_date)
                ? _date
                : base.subscription.firstBillingDate)
          : _date,
      category: _category,
    );
    final receiptsActions = ref.read(receiptActionsProvider);
    final draft = SubscriptionDraft(
      subscription: sub,
      uncertain: uncertain,
      missing: missing,
      sourceLabel:
          'From a ${widget.import.type.isImage ? 'scanned receipt' : 'PDF receipt'}',
      onSaved: (id) async {
        await receiptsActions.save(_receipt(subscriptionId: id));
        _saved = true;
      },
    );
    final router = GoRouter.of(context);
    await router.push(SubRoutes.create, extra: draft);
    if (_saved && mounted) context.pop();
  }

  Future<void> _updatePrice(Subscription s, int minor) async {
    final ok = await confirmOv(
      context,
      title: 'Update ${s.serviceName} price?',
      message:
          'Your record says ${format(s.price)}. This receipt shows '
          '${format(Money(minor, s.currency))}. The change is added to the '
          'subscription history.',
      confirmLabel: 'Update price',
    );
    if (!ok || !mounted) return;
    try {
      await ref
          .read(subscriptionActionsProvider)
          .update(s, s.copyWith(amountMinor: minor));
      if (mounted) showOvSnack(context, 'Price updated.');
    } on AppException catch (e) {
      if (mounted) showOvSnack(context, e.message, error: true);
    }
  }

  Future<bool> _confirmLeave() async {
    if (_saved) return true;
    final leave = await confirmOv(
      context,
      title: 'Discard this receipt?',
      message:
          'Nothing has been saved. The file will be removed from this phone.',
      confirmLabel: 'Discard',
      destructive: true,
    );
    if (leave) await ref.read(receiptActionsProvider).discard(widget.import);
    return leave;
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final actions = ref.read(receiptActionsProvider);
    ref.watch(subscriptionsProvider);
    ref.watch(receiptsProvider);
    final matches = actions.matchingSubscriptions(_merchant.text, x.serviceId);
    if (!_linkDecided && matches.length == 1) _linkedId = matches.single.id;
    final linked = matches.where((m) => m.id == _linkedId).firstOrNull;
    final minor = _minor;
    final priceChange = linked == null || minor == null
        ? null
        : observedPriceChange(linked, minor, _currency);
    final others = x.amountCandidates
        .where((a) => a.minor != minor || a.currency != _currency)
        .map((a) => Money(a.minor, a.currency))
        .toSet()
        .take(4)
        .toList();

    InputDecoration deco(String label, bool flagged, String? reason) =>
        InputDecoration(
          labelText: label,
          counterText: '',
          helperText: flagged ? (reason ?? 'Detected — please check') : null,
          helperMaxLines: 2,
          helperStyle: flagged
              ? TextStyle(color: c.accentText, fontSize: 12.5)
              : null,
          enabledBorder: flagged
              ? OutlineInputBorder(
                  borderRadius: OvRadius.mdAll,
                  borderSide: BorderSide(color: c.accent),
                )
              : null,
        );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final router = GoRouter.of(context);
        if (await _confirmLeave()) router.pop();
      },
      child: OvSubpageScaffold(
        title: 'Review receipt',
        bottom: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (linked == null && _kind == ReceiptKind.subscription) ...[
              OvPrimaryButton(
                key: const Key('review-create-subscription'),
                label: 'Create subscription',
                icon: Icons.add,
                onPressed: _busy ? null : _createSubscription,
              ),
              const SizedBox(height: OvSpace.sm),
              OvSecondaryButton(
                key: const Key('review-save'),
                label: 'Save receipt only',
                onPressed: _busy ? null : _saveReceipt,
              ),
            ] else
              OvPrimaryButton(
                key: const Key('review-save'),
                label: linked == null
                    ? 'Save receipt'
                    : 'Save receipt to ${linked.serviceName}',
                loading: _busy,
                onPressed: _saveReceipt,
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            OvSpace.gutter,
            OvSpace.sm,
            OvSpace.gutter,
            OvSpace.xxl,
          ),
          children: [
            ReceiptPreview(
              localFile: widget.import.localFile,
              type: widget.import.type,
              height: 200,
            ),
            const SizedBox(height: OvSpace.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.import.usedOcr
                        ? 'Read on this phone with OCR'
                        : 'Text read from the PDF',
                    style: OvType.mono(c.textSecondary, size: 12),
                  ),
                ),
                TextButton.icon(
                  key: const Key('review-retake'),
                  onPressed: () async {
                    await actions.discard(widget.import);
                    _saved = true;
                    if (!context.mounted) return;
                    final source = widget.import.source;
                    // The root navigator's context outlives this screen.
                    final rootContext = Navigator.of(
                      context,
                      rootNavigator: true,
                    ).context;
                    context.pop();
                    await startReceiptImport(rootContext, source);
                  },
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(
                    widget.import.source == ReceiptSource.camera
                        ? 'Retake'
                        : 'Choose another',
                  ),
                ),
              ],
            ),
            for (final w in widget.import.warnings)
              Padding(
                padding: const EdgeInsets.only(top: OvSpace.sm),
                child: OvCard(
                  highlighted: true,
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: c.accent),
                      const SizedBox(width: OvSpace.md),
                      Expanded(
                        child: Text(
                          w,
                          style: TextStyle(color: c.textPrimary, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (ref.watch(aiEnabledProvider) &&
                widget.import.rawText.trim().isNotEmpty &&
                (!x.amountMinor.isCertain || !x.merchant.isCertain)) ...[
              const SizedBox(height: OvSpace.md),
              OvSecondaryButton(
                key: const Key('review-ask-ai'),
                label: _asking ? 'Asking AI…' : 'Ask AI to read this receipt',
                onPressed: _asking ? null : _askAi,
              ),
            ],
            if (_aiFilled)
              Padding(
                padding: const EdgeInsets.only(top: OvSpace.sm),
                child: Text(
                  'AI SUGGESTIONS FILLED IN · CHECK THE HIGHLIGHTED FIELDS',
                  key: const Key('review-ai-note'),
                  style: OvType.label(
                    OvColors.of(context).accentText,
                    size: 10,
                  ),
                ),
              ),
            const OvSectionLabel(
              'Details',
              padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
            ),
            TextFormField(
              key: const Key('review-merchant'),
              controller: _merchant,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: deco(
                'Merchant or service',
                _flag(DraftField.serviceName, x.merchant),
                x.merchant.reason,
              ),
              onChanged: (_) =>
                  setState(() => _touched.add(DraftField.serviceName)),
            ),
            const SizedBox(height: OvSpace.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('review-amount'),
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    style: OvType.mono(c.textPrimary, size: 16),
                    decoration: deco(
                      'Amount',
                      _flag(DraftField.amount, x.amountMinor),
                      x.amountMinor.reason,
                    ),
                    onChanged: (_) =>
                        setState(() => _touched.add(DraftField.amount)),
                  ),
                ),
                const SizedBox(width: OvSpace.sm),
                OutlinedButton(
                  key: const Key('review-currency'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(96, 58),
                    shape: const RoundedRectangleBorder(
                      borderRadius: OvRadius.mdAll,
                    ),
                    side: BorderSide(
                      color: _flag(DraftField.currency, x.currency)
                          ? c.accent
                          : c.border,
                    ),
                  ),
                  onPressed: () async {
                    final v = await pickCurrency(context, _currency);
                    if (v != null) {
                      setState(() {
                        _currency = v;
                        _touched.add(DraftField.currency);
                      });
                    }
                  },
                  child: Text(
                    _currency,
                    style: OvType.mono(c.textPrimary, size: 15),
                  ),
                ),
              ],
            ),
            if (_flag(DraftField.currency, x.currency) &&
                x.currency.reason != null)
              Padding(
                padding: const EdgeInsets.only(top: OvSpace.xs),
                child: Text(
                  x.currency.reason!,
                  style: TextStyle(color: c.accentText, fontSize: 12.5),
                ),
              ),
            if (others.isNotEmpty) ...[
              const SizedBox(height: OvSpace.sm),
              Text(
                'Other amounts on the receipt',
                style: OvType.mono(c.textSecondary, size: 12),
              ),
              const SizedBox(height: OvSpace.xs),
              Wrap(
                spacing: OvSpace.sm,
                runSpacing: OvSpace.sm,
                children: [
                  for (final m in others)
                    ActionChip(
                      label: Text(
                        format(m),
                        style: OvType.mono(c.textPrimary, size: 13),
                      ),
                      onPressed: () => setState(() {
                        _currency = m.currency;
                        _amount.text = Money.toInput(m.minor, m.currency);
                        _touched
                          ..add(DraftField.amount)
                          ..add(DraftField.currency);
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: OvSpace.md),
            OvGroup(
              children: [
                OvRow(
                  key: const Key('review-date'),
                  icon: Icons.event_outlined,
                  title: 'Date',
                  subtitle:
                      _date.display() +
                      (_flag(DraftField.startDate, x.transactionDate)
                          ? '  · ${x.transactionDate.reason ?? 'check'}'
                          : ''),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _date.toDateTime(),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) {
                      setState(() {
                        _date = LocalDate.fromDateTime(d);
                        _touched.add(DraftField.startDate);
                      });
                    }
                  },
                ),
                OvRow(
                  icon: Icons.sell_outlined,
                  title: 'Category',
                  subtitle: _category.label,
                  onTap: () async {
                    final v = await pickOption<SubscriptionCategory>(
                      context,
                      title: 'Category',
                      options: SubscriptionCategory.values,
                      current: _category,
                      labelOf: (c) => c.label,
                    );
                    if (v != null) {
                      setState(() {
                        _category = v;
                        _touched.add(DraftField.category);
                      });
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: OvSpace.md),
            TextFormField(
              controller: _plan,
              maxLength: 80,
              decoration: deco('Plan (optional)', false, null),
              onChanged: (_) => _touched.add(DraftField.plan),
            ),
            const OvSectionLabel(
              'Type',
              padding: EdgeInsets.only(top: OvSpace.md, bottom: OvSpace.sm),
            ),
            OvPillTabs<ReceiptKind>(
              options: ReceiptKind.values,
              selected: _kind,
              padding: EdgeInsets.zero,
              wrap: true,
              labelOf: (k) => switch (k) {
                ReceiptKind.subscription => 'Subscription',
                ReceiptKind.document => 'Document',
                ReceiptKind.bill => 'Bill',
              },
              onSelected: (k) => setState(() => _kind = k),
            ),
            if (x.interval.value != null ||
                x.isTrial ||
                x.renewalDate.value != null) ...[
              const OvSectionLabel(
                'Also detected',
                padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
              ),
              if (x.interval.value != null)
                _Detected(
                  'Billing cycle',
                  x.interval.value!.label,
                  !x.interval.isCertain,
                ),
              if (x.isTrial)
                _Detected(
                  'Free trial',
                  x.trialEnd.value == null
                      ? 'Yes'
                      : 'Ends ${x.trialEnd.value!.display()}',
                  !x.trialEnd.isCertain,
                ),
              if (x.renewalDate.value != null)
                _Detected(
                  'Renews',
                  x.renewalDate.value!.display(),
                  !x.renewalDate.isCertain,
                ),
            ],
            if (matches.isNotEmpty) ...[
              const OvSectionLabel(
                'Matches your ledger',
                padding: EdgeInsets.only(top: OvSpace.xl, bottom: OvSpace.sm),
              ),
              OvGroup(
                children: [
                  for (final m in matches.take(3))
                    OvRow(
                      key: Key('review-link-${m.id}'),
                      icon: m.id == _linkedId ? Icons.link : Icons.link_off,
                      title: m.serviceName,
                      subtitle:
                          '${format(m.price)} / ${m.interval.per} · '
                          '${m.id == _linkedId ? 'receipt will be linked' : 'tap to link'}',
                      onTap: () => setState(() {
                        _linkDecided = true;
                        _linkedId = _linkedId == m.id ? null : m.id;
                      }),
                    ),
                ],
              ),
            ],
            if (priceChange != null && linked != null && minor != null) ...[
              const SizedBox(height: OvSpace.md),
              OvCard(
                key: const Key('review-price-change'),
                highlighted: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Possible price change: ${linked.serviceName} is recorded at '
                      '${format(linked.price)}, this receipt shows ${format(Money(minor, _currency))}.',
                      style: TextStyle(color: c.textPrimary, fontSize: 14),
                    ),
                    const SizedBox(height: OvSpace.sm),
                    OvSecondaryButton(
                      key: const Key('review-update-price'),
                      label: 'Update recorded price',
                      onPressed: () => _updatePrice(linked, minor),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Detected extends StatelessWidget {
  const _Detected(this.label, this.value, this.uncertain);
  final String label;
  final String value;
  final bool uncertain;

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: c.textSecondary, fontSize: 14),
            ),
          ),
          OvUrgentText(
            uncertain ? '$value · check' : value,
            urgent: uncertain,
            color: c.textPrimary,
            size: 13,
          ),
        ],
      ),
    );
  }
}
