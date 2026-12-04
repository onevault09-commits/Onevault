import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/currencies.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/ov_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/ov_brand.dart';
import '../../../core/widgets/ov_controls.dart';
import '../../../core/widgets/ov_surfaces.dart';
import '../../../shared/providers.dart';
import '../../reminders/application/reminder_sync.dart';
import '../../settings/presentation/preference_pickers.dart';
import '../application/ledger_providers.dart';
import '../application/subscription_actions.dart';
import '../data/subscription_repository.dart';
import '../domain/billing.dart';
import '../domain/detection.dart';
import '../domain/service_catalog.dart';
import '../domain/subscription.dart';
import '../domain/subscription_draft.dart';
import 'service_picker.dart';
import 'sub_routes.dart';

/// Add or edit a subscription. With a [draft], fields extracted from a
/// receipt or email are pre-filled and uncertain ones are highlighted;
/// nothing is saved until the user confirms.
class SubscriptionFormScreen extends ConsumerStatefulWidget {
  const SubscriptionFormScreen({super.key, this.existing, this.draft});

  final Subscription? existing;
  final SubscriptionDraft? draft;

  @override
  ConsumerState<SubscriptionFormScreen> createState() =>
      _SubscriptionFormScreenState();
}

class _SubscriptionFormScreenState
    extends ConsumerState<SubscriptionFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _plan;
  late final TextEditingController _amount;
  late final TextEditingController _website;
  late final TextEditingController _notes;
  late String _currency;
  late BillingInterval _interval;
  late SubscriptionStatus _status;
  late SubscriptionCategory _category;
  late LocalDate _start;
  late LocalDate _firstBilling;
  LocalDate? _trialEnd;
  String? _serviceId;
  bool _firstBillingTouched = false;
  bool _busy = false;
  late Set<DraftField> _uncertain;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final today = ref.read(todayProvider);
    final s = widget.existing ?? widget.draft?.subscription;
    _uncertain = {...?widget.draft?.uncertain, ...?widget.draft?.missing};
    _name = TextEditingController(text: s?.serviceName ?? '');
    _plan = TextEditingController(text: s?.plan ?? '');
    _currency = s?.currency ?? ref.read(preferredCurrencyProvider);
    _amount = TextEditingController(
      text:
          s == null ||
              (widget.draft?.missing.contains(DraftField.amount) ?? false)
          ? ''
          : Money.toInput(s.amountMinor, s.currency),
    );
    _website = TextEditingController(text: s?.website ?? '');
    _notes = TextEditingController(text: s?.notes ?? '');
    _interval = s?.interval ?? BillingInterval.monthly;
    _status = s?.status ?? SubscriptionStatus.active;
    _category = s?.category ?? SubscriptionCategory.other;
    _start = s?.startDate ?? today;
    _firstBilling = s?.firstBillingDate ?? today;
    _trialEnd = s?.trialEndDate;
    _serviceId = s?.serviceId;
    _firstBillingTouched = _isEdit;
  }

  @override
  void dispose() {
    for (final c in [_name, _plan, _amount, _website, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncAnchor() {
    if (_firstBillingTouched) return;
    _firstBilling = _status == SubscriptionStatus.trial && _trialEnd != null
        ? _trialEnd!
        : _start;
  }

  void _clearUncertain(DraftField f) {
    if (_uncertain.contains(f)) setState(() => _uncertain.remove(f));
  }

  Subscription? _build() {
    final minor = Money.parseMinor(_amount.text, _currency);
    if (minor == null) return null;
    final base = widget.existing;
    final draft = widget.draft?.subscription;
    return Subscription(
      id: base?.id ?? '',
      serviceName: _name.text.trim(),
      serviceId: _serviceId,
      plan: _plan.text.trim(),
      amountMinor: minor,
      currency: _currency,
      interval: _interval,
      startDate: _start,
      firstBillingDate: _firstBilling,
      trialEndDate: _status == SubscriptionStatus.trial
          ? _trialEnd
          : base?.trialEndDate ?? _trialEnd,
      category: _category,
      status: _status,
      archived: base?.archived ?? false,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      website: _website.text.trim().isEmpty ? null : _website.text.trim(),
      source: base?.source ?? draft?.source ?? SubscriptionSource.manual,
      sourceRef: base?.sourceRef ?? draft?.sourceRef,
      cancelledOn: _status == SubscriptionStatus.cancelled
          ? (base?.cancelledOn ?? ref.read(todayProvider))
          : null,
      pausedOn: _status == SubscriptionStatus.paused
          ? (base?.pausedOn ?? ref.read(todayProvider))
          : null,
    );
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!(_form.currentState?.validate() ?? false)) return;
    final s = _build();
    if (s == null) return;
    final problems = s.validate();
    if (problems.isNotEmpty) {
      showOvSnack(context, problems.first, error: true);
      return;
    }
    if (_uncertain.isNotEmpty) {
      final ok = await confirmOv(
        context,
        title: 'Some details are unconfirmed',
        message:
            'Highlighted fields were detected automatically and may be '
            'wrong. Save only if you have checked them.',
        confirmLabel: 'I checked them',
      );
      if (!ok || !mounted) return;
    }
    final actions = ref.read(subscriptionActionsProvider);
    final nameChanged =
        !_isEdit ||
        normalizeServiceName(widget.existing!.serviceName) !=
            normalizeServiceName(s.serviceName);
    if (nameChanged) {
      final dups = actions.duplicatesOf(s);
      if (dups.isNotEmpty) {
        final proceed = await _confirmDuplicates(dups);
        if (!proceed || !mounted) return;
      }
    }
    setState(() => _busy = true);
    try {
      WriteResult? result;
      String? id;
      if (_isEdit) {
        result = await actions.update(widget.existing!, s);
        id = widget.existing!.id;
      } else {
        final (newId, r) = await actions.create(s);
        id = newId;
        result = r;
        await widget.draft?.onSaved?.call(newId);
        await _maybeAskNotifications();
      }
      if (!mounted) return;
      showOvSnack(
        context,
        result == WriteResult.queuedOffline
            ? 'Saved on this phone. It will sync when you are back online.'
            : result == null
            ? 'No changes to save.'
            : _isEdit
            ? 'Changes saved.'
            : '${s.serviceName} added.',
      );
      if (_isEdit) {
        context.pop();
      } else {
        context.pushReplacement(SubRoutes.detail(id));
      }
    } on AppException catch (e) {
      if (mounted) showOvSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _maybeAskNotifications() async {
    final local = ref.read(localSettingsProvider);
    if (local.getBool('notifPrompted') == true) return;
    await local.setBool('notifPrompted', true);
    if (!mounted) return;
    final ok = await confirmOv(
      context,
      title: 'Get renewal reminders?',
      message:
          'OneVault can remind you before renewals and before free '
          'trials end. Reminders are created on this phone only.',
      confirmLabel: 'Allow',
    );
    if (ok) await ref.read(reminderSyncProvider).requestPermission();
  }

  Future<bool> _confirmDuplicates(List<DuplicateMatch> dups) async {
    final c = OvColors.of(context);
    final exact = dups.any((d) => d.strength == DuplicateStrength.exact);
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          exact ? 'Possible duplicate' : 'Already tracking this service',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final d in dups.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: OvSpace.sm),
                child: Text(
                  '• ${d.existing.serviceName}'
                  '${d.existing.plan.isEmpty ? '' : ' (${d.existing.plan})'} — '
                  '${format(d.existing.price)} / ${d.existing.interval.per}\n  ${d.reason}',
                  style: TextStyle(color: c.textPrimary, fontSize: 14),
                ),
              ),
            Text(
              'Save anyway only if this is a separate subscription.',
              style: TextStyle(color: c.textSecondary, fontSize: 13.5),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Go back'),
          ),
          TextButton(
            key: const Key('duplicate-save-anyway'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save anyway'),
          ),
        ],
      ),
    );
    return r ?? false;
  }

  Future<LocalDate?> _pickDate(LocalDate initial, {LocalDate? first}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.toDateTime(),
      firstDate: (first ?? LocalDate(2000, 1, 1)).toDateTime(),
      lastDate: DateTime(2100),
    );
    return picked == null ? null : LocalDate.fromDateTime(picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = OvColors.of(context);
    final today = ref.watch(todayProvider);
    final preview = _build();
    final next = preview == null ? null : Billing.nextCharge(preview, today);
    final draftLabel = widget.draft?.sourceLabel;

    InputDecoration deco(
      String label,
      DraftField? f, {
      String? hint,
      String? helper,
    }) => InputDecoration(
      labelText: label,
      counterText: '',
      hintText: hint,
      helperText: f != null && _uncertain.contains(f)
          ? 'Detected — please check'
          : helper,
      helperStyle: f != null && _uncertain.contains(f)
          ? TextStyle(color: c.accentText, fontSize: 12.5)
          : null,
      enabledBorder: f != null && _uncertain.contains(f)
          ? OutlineInputBorder(
              borderRadius: OvRadius.mdAll,
              borderSide: BorderSide(color: c.accent),
            )
          : null,
    );

    return OvSubpageScaffold(
      title: _isEdit
          ? 'Edit subscription'
          : (widget.draft != null ? 'Review details' : 'Add subscription'),
      bottom: OvPrimaryButton(
        key: const Key('form-save'),
        label: _isEdit
            ? 'Save changes'
            : (widget.draft != null ? 'Confirm and save' : 'Save subscription'),
        loading: _busy,
        onPressed: _save,
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            OvSpace.gutter,
            OvSpace.sm,
            OvSpace.gutter,
            OvSpace.xxl,
          ),
          children: [
            if (draftLabel != null) ...[
              OvCard(
                highlighted: _uncertain.isNotEmpty,
                child: Row(
                  children: [
                    Icon(Icons.fact_check_outlined, color: c.textPrimary),
                    const SizedBox(width: OvSpace.md),
                    Expanded(
                      child: Text(
                        '$draftLabel. Check every field before saving'
                        '${_uncertain.isEmpty ? '.' : ' — ${_uncertain.length} need attention.'}',
                        style: TextStyle(color: c.textPrimary, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OvSpace.lg),
            ],
            OvSecondaryButton(
              key: const Key('form-pick-service'),
              label: 'Choose from common services',
              icon: Icons.search,
              onPressed: () async {
                final picked = await pickService(context);
                if (picked == null || !mounted) return;
                setState(() {
                  if (picked.service != null) {
                    final s = picked.service!;
                    _name.text = s.name;
                    _serviceId = s.id;
                    _category = s.category;
                    if (_website.text.isEmpty) _website.text = s.website;
                  } else {
                    _name.text = picked.customName!;
                    _serviceId = matchCatalog(picked.customName!)?.id;
                  }
                  _uncertain.remove(DraftField.serviceName);
                });
              },
            ),
            const SizedBox(height: OvSpace.md),
            TextFormField(
              key: const Key('form-name'),
              controller: _name,
              decoration: deco('Service name', DraftField.serviceName),
              textCapitalization: TextCapitalization.words,
              maxLength: Subscription.maxNameLength,
              onChanged: (_) {
                _clearUncertain(DraftField.serviceName);
                _serviceId = catalogById(_serviceId)?.name == _name.text
                    ? _serviceId
                    : matchCatalog(_name.text)?.id;
              },
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter a service name.' : null,
            ),
            TextFormField(
              key: const Key('form-plan'),
              controller: _plan,
              decoration: deco(
                'Plan (optional)',
                DraftField.plan,
                hint: 'e.g. Standard, 200 GB',
              ),
              maxLength: Subscription.maxPlanLength,
              onChanged: (_) => _clearUncertain(DraftField.plan),
            ),
            Builder(
              builder: (context) {
                // Side by side normally; stacked with large text so the
                // label and the button never get squeezed or misaligned.
                final large =
                    MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;
                final amountField = TextFormField(
                  key: const Key('form-amount'),
                  controller: _amount,
                  decoration: deco(
                    'Price per ${_interval.per}',
                    DraftField.amount,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  style: OvType.mono(c.textPrimary, size: 16),
                  onChanged: (_) =>
                      setState(() => _uncertain.remove(DraftField.amount)),
                  validator: (v) {
                    final m = Money.parseMinor(v ?? '', _currency);
                    if (m == null) {
                      final d = Currencies.of(_currency).digits;
                      return d == 0
                          ? 'Enter a whole amount.'
                          : 'Enter an amount (max $d decimals).';
                    }
                    if (m > Subscription.maxAmountMinor) {
                      return 'Amount is too large.';
                    }
                    return null;
                  },
                );
                final currencyButton = OutlinedButton(
                  key: const Key('form-currency'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(96, 56),
                    shape: const RoundedRectangleBorder(
                      borderRadius: OvRadius.mdAll,
                    ),
                    side: BorderSide(
                      color: _uncertain.contains(DraftField.currency)
                          ? c.accent
                          : c.border,
                    ),
                  ),
                  onPressed: () async {
                    final v = await pickCurrency(context, _currency);
                    if (v != null) {
                      setState(() {
                        _currency = v;
                        _uncertain.remove(DraftField.currency);
                      });
                      _form.currentState?.validate();
                    }
                  },
                  child: Text(
                    _currency,
                    style: OvType.mono(
                      c.textPrimary,
                      size: 15,
                      weight: FontWeight.w500,
                    ),
                  ),
                );
                if (large) {
                  return Column(
                    key: const Key('form-amount-stacked'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      amountField,
                      const SizedBox(height: OvSpace.sm),
                      currencyButton,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: amountField),
                    const SizedBox(width: OvSpace.sm),
                    currencyButton,
                  ],
                );
              },
            ),
            const OvSectionLabel(
              'Billing cycle',
              padding: EdgeInsets.only(top: OvSpace.lg, bottom: OvSpace.sm),
            ),
            OvPillTabs<BillingInterval>(
              options: BillingInterval.values,
              selected: _interval,
              padding: EdgeInsets.zero,
              wrap: true,
              labelOf: (i) => i.label,
              onSelected: (i) => setState(() {
                _interval = i;
                _uncertain.remove(DraftField.interval);
              }),
            ),
            const OvSectionLabel(
              'Status',
              padding: EdgeInsets.only(top: OvSpace.lg, bottom: OvSpace.sm),
            ),
            OvPillTabs<SubscriptionStatus>(
              options: SubscriptionStatus.values,
              selected: _status,
              padding: EdgeInsets.zero,
              wrap: true,
              labelOf: (s) => s.label,
              onSelected: (s) => setState(() {
                _status = s;
                if (s == SubscriptionStatus.trial && _trialEnd == null) {
                  _trialEnd = _start.addDays(30);
                }
                _syncAnchor();
              }),
            ),
            const OvSectionLabel(
              'Dates',
              padding: EdgeInsets.only(top: OvSpace.lg, bottom: OvSpace.sm),
            ),
            OvGroup(
              children: [
                OvRow(
                  key: const Key('form-start'),
                  icon: Icons.event_outlined,
                  title: _status == SubscriptionStatus.trial
                      ? 'Trial started'
                      : 'Started',
                  subtitle:
                      _start.display() +
                      (_uncertain.contains(DraftField.startDate)
                          ? '  · check'
                          : ''),
                  onTap: () async {
                    final d = await _pickDate(_start);
                    if (d != null) {
                      setState(() {
                        _start = d;
                        _uncertain.remove(DraftField.startDate);
                        if (_firstBilling.isBefore(_start)) {
                          _firstBillingTouched = false;
                        }
                        _syncAnchor();
                      });
                    }
                  },
                ),
                if (_status == SubscriptionStatus.trial)
                  OvRow(
                    key: const Key('form-trial-end'),
                    icon: Icons.hourglass_bottom,
                    title: 'Trial ends',
                    subtitle:
                        (_trialEnd?.display() ?? 'Choose a date') +
                        (_uncertain.contains(DraftField.trialEnd)
                            ? '  · check'
                            : ''),
                    onTap: () async {
                      final d = await _pickDate(
                        _trialEnd ?? _start,
                        first: _start,
                      );
                      if (d != null) {
                        setState(() {
                          _trialEnd = d;
                          _uncertain.remove(DraftField.trialEnd);
                          _syncAnchor();
                        });
                      }
                    },
                  ),
                OvRow(
                  key: const Key('form-first-billing'),
                  icon: Icons.payments_outlined,
                  title: _status == SubscriptionStatus.trial
                      ? 'First payment after trial'
                      : 'First payment',
                  subtitle:
                      '${_firstBilling.display()} · renewals repeat from this date',
                  onTap: () async {
                    final d = await _pickDate(_firstBilling, first: _start);
                    if (d != null) {
                      setState(() {
                        _firstBilling = d;
                        _firstBillingTouched = true;
                      });
                    }
                  },
                ),
              ],
            ),
            if (next != null) ...[
              const SizedBox(height: OvSpace.sm),
              Text(
                'Next ${_status == SubscriptionStatus.trial ? 'charge' : 'renewal'}: '
                '${next.display()} (${today.daysUntil(next) == 0 ? 'today' : 'in ${today.daysUntil(next)} days'})',
                style: OvType.mono(c.textSecondary, size: 12.5),
              ),
            ],
            const OvSectionLabel(
              'Details',
              padding: EdgeInsets.only(top: OvSpace.lg, bottom: OvSpace.sm),
            ),
            OvGroup(
              children: [
                OvRow(
                  key: const Key('form-category'),
                  icon: Icons.sell_outlined,
                  title: 'Category',
                  subtitle:
                      _category.label +
                      (_uncertain.contains(DraftField.category)
                          ? '  · check'
                          : ''),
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
                        _uncertain.remove(DraftField.category);
                      });
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: OvSpace.md),
            TextFormField(
              controller: _website,
              decoration: const InputDecoration(
                labelText: 'Website (optional)',
                counterText: '',
              ),
              keyboardType: TextInputType.url,
              maxLength: Subscription.maxWebsiteLength,
              validator: (v) {
                final s = (v ?? '').trim();
                if (s.isEmpty) return null;
                final u = Uri.tryParse(s.startsWith('http') ? s : 'https://$s');
                return u == null || !u.host.contains('.')
                    ? 'Enter a valid web address.'
                    : null;
              },
            ),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                helperText: 'Never store passwords or card numbers here.',
              ),
              maxLines: 3,
              maxLength: Subscription.maxNotesLength,
              validator: (v) => looksSensitive(v ?? '')
                  ? 'This looks like a password or card number. Please remove it.'
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// Heuristic guard so notes are not used as a credential vault.
bool looksSensitive(String s) {
  final digits = s.replaceAll(RegExp(r'[\s-]'), '');
  if (RegExp(r'\d{13,19}').hasMatch(digits)) return true;
  return RegExp(
    r'(password|passcode|pwd|cvv|pin)\s*[:=]',
    caseSensitive: false,
  ).hasMatch(s);
}
