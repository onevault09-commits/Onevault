import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';

enum BillingInterval {
  weekly('Weekly', 'week'),
  monthly('Monthly', 'month'),
  quarterly('Quarterly', 'quarter'),
  halfYearly('Every 6 months', '6 months'),
  yearly('Yearly', 'year');

  const BillingInterval(this.label, this.per);
  final String label;
  final String per;

  /// Months per period (weekly handled separately).
  int get months => switch (this) {
    weekly => 0,
    monthly => 1,
    quarterly => 3,
    halfYearly => 6,
    yearly => 12,
  };
}

enum SubscriptionStatus {
  active('Active'),
  trial('Free trial'),
  paused('Paused'),
  cancelled('Cancelled');

  const SubscriptionStatus(this.label);
  final String label;

  bool get isBilling => this == active || this == trial;
}

enum SubscriptionCategory {
  streaming('Streaming'),
  music('Music'),
  software('Software'),
  cloud('Cloud storage'),
  gaming('Gaming'),
  education('Education'),
  productivity('Productivity'),
  telecom('Telecom'),
  shopping('Shopping'),
  fitness('Fitness'),
  other('Other');

  const SubscriptionCategory(this.label);
  final String label;
}

enum SubscriptionSource { manual, receipt, gmail }

T enumByName<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

/// A recurring subscription, bill or free trial in the user's ledger.
class Subscription {
  const Subscription({
    required this.id,
    required this.serviceName,
    this.serviceId,
    this.plan = '',
    required this.amountMinor,
    required this.currency,
    required this.interval,
    required this.startDate,
    required this.firstBillingDate,
    this.trialEndDate,
    required this.category,
    required this.status,
    this.archived = false,
    this.notes,
    this.website,
    this.source = SubscriptionSource.manual,
    this.sourceRef,
    this.cancelledOn,
    this.pausedOn,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String serviceName;

  /// Catalogue id when the service is known (e.g. "netflix").
  final String? serviceId;
  final String plan;

  /// Price per billing period in integer minor units of [currency].
  final int amountMinor;

  /// Original ISO-4217 currency; never converted implicitly.
  final String currency;
  final BillingInterval interval;

  /// When the user subscribed (or the trial started).
  final LocalDate startDate;

  /// Billing anchor: the first paid charge. Renewals repeat from here, so
  /// month-end anchors survive short months.
  final LocalDate firstBillingDate;
  final LocalDate? trialEndDate;
  final SubscriptionCategory category;
  final SubscriptionStatus status;
  final bool archived;
  final String? notes;
  final String? website;
  final SubscriptionSource source;

  /// De-duplication key for imports (hashed message/receipt reference).
  final String? sourceRef;
  final LocalDate? cancelledOn;
  final LocalDate? pausedOn;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  static const maxNameLength = 80;
  static const maxPlanLength = 80;
  static const maxNotesLength = 500;
  static const maxWebsiteLength = 200;
  static const maxAmountMinor = 1000000000000;

  Money get price => Money(amountMinor, currency);

  bool get isTrial => status == SubscriptionStatus.trial;

  /// Visible in the main ledger (not archived).
  bool get isListed => !archived;

  /// Validates business rules; returns a list of human-readable problems.
  List<String> validate() {
    final errors = <String>[];
    final name = serviceName.trim();
    if (name.isEmpty) errors.add('Enter a service name.');
    if (name.length > maxNameLength) errors.add('Service name is too long.');
    if (plan.length > maxPlanLength) errors.add('Plan name is too long.');
    if (amountMinor < 0 || amountMinor > maxAmountMinor) {
      errors.add('Enter a valid amount.');
    }
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      errors.add('Choose a currency.');
    }
    if ((notes?.length ?? 0) > maxNotesLength) {
      errors.add('Notes are too long.');
    }
    if ((website?.length ?? 0) > maxWebsiteLength) {
      errors.add('Website is too long.');
    }
    if (status == SubscriptionStatus.trial && trialEndDate == null) {
      errors.add('A free trial needs an end date.');
    }
    if (trialEndDate != null && trialEndDate!.isBefore(startDate)) {
      errors.add('The trial cannot end before it starts.');
    }
    if (firstBillingDate.isBefore(startDate)) {
      errors.add('The first payment cannot be before the start date.');
    }
    return errors;
  }

  Subscription copyWith({
    String? id,
    String? serviceName,
    String? Function()? serviceId,
    String? plan,
    int? amountMinor,
    String? currency,
    BillingInterval? interval,
    LocalDate? startDate,
    LocalDate? firstBillingDate,
    LocalDate? Function()? trialEndDate,
    SubscriptionCategory? category,
    SubscriptionStatus? status,
    bool? archived,
    String? Function()? notes,
    String? Function()? website,
    SubscriptionSource? source,
    String? Function()? sourceRef,
    LocalDate? Function()? cancelledOn,
    LocalDate? Function()? pausedOn,
  }) => Subscription(
    id: id ?? this.id,
    serviceName: serviceName ?? this.serviceName,
    serviceId: serviceId != null ? serviceId() : this.serviceId,
    plan: plan ?? this.plan,
    amountMinor: amountMinor ?? this.amountMinor,
    currency: currency ?? this.currency,
    interval: interval ?? this.interval,
    startDate: startDate ?? this.startDate,
    firstBillingDate: firstBillingDate ?? this.firstBillingDate,
    trialEndDate: trialEndDate != null ? trialEndDate() : this.trialEndDate,
    category: category ?? this.category,
    status: status ?? this.status,
    archived: archived ?? this.archived,
    notes: notes != null ? notes() : this.notes,
    website: website != null ? website() : this.website,
    source: source ?? this.source,
    sourceRef: sourceRef != null ? sourceRef() : this.sourceRef,
    cancelledOn: cancelledOn != null ? cancelledOn() : this.cancelledOn,
    pausedOn: pausedOn != null ? pausedOn() : this.pausedOn,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  /// Firestore representation (timestamps are added by the repository).
  Map<String, Object?> toFirestore() => {
    'serviceName': serviceName.trim(),
    'serviceId': serviceId,
    'plan': plan.trim(),
    'amountMinor': amountMinor,
    'currency': currency,
    'interval': interval.name,
    'startDate': startDate.toIso(),
    'firstBillingDate': firstBillingDate.toIso(),
    'trialEndDate': trialEndDate?.toIso(),
    'category': category.name,
    'status': status.name,
    'archived': archived,
    'notes': _blankToNull(notes),
    'website': _blankToNull(website),
    'source': source.name,
    'sourceRef': sourceRef,
    'cancelledOn': cancelledOn?.toIso(),
    'pausedOn': pausedOn?.toIso(),
    'pendingDeletion': false,
  };

  static String? _blankToNull(String? s) =>
      s == null || s.trim().isEmpty ? null : s.trim();

  /// Parses a stored document. Returns null if required data is malformed,
  /// so one corrupt record never breaks the whole ledger.
  static Subscription? fromFirestore(String id, Map<String, Object?> d) {
    // A field with an unexpected type (e.g. a record written by an older,
    // incompatible build) must not throw: that would fail the whole ledger
    // stream. Such records are skipped and counted (see [isReadable]).
    try {
      return _decode(id, d);
    } on TypeError {
      return null;
    }
  }

  /// Whether a stored document can be shown by this version. Records marked
  /// for deletion are readable (just hidden).
  static bool isReadable(String id, Map<String, Object?> d) =>
      d['pendingDeletion'] == true || fromFirestore(id, d) != null;

  static Subscription? _decode(String id, Map<String, Object?> d) {
    final start = LocalDate.tryParse(d['startDate'] as String?);
    final first = LocalDate.tryParse(d['firstBillingDate'] as String?) ?? start;
    final amount = d['amountMinor'];
    final currency = d['currency'];
    final name = d['serviceName'];
    if (start == null || first == null || amount is! int) return null;
    if (currency is! String || name is! String) return null;
    if (d['pendingDeletion'] == true) return null;
    return Subscription(
      id: id,
      serviceName: name,
      serviceId: d['serviceId'] as String?,
      plan: (d['plan'] as String?) ?? '',
      amountMinor: amount,
      currency: currency,
      interval: enumByName(
        BillingInterval.values,
        d['interval'],
        BillingInterval.monthly,
      ),
      startDate: start,
      firstBillingDate: first,
      trialEndDate: LocalDate.tryParse(d['trialEndDate'] as String?),
      category: enumByName(
        SubscriptionCategory.values,
        d['category'],
        SubscriptionCategory.other,
      ),
      status: enumByName(
        SubscriptionStatus.values,
        d['status'],
        SubscriptionStatus.active,
      ),
      archived: d['archived'] == true,
      notes: d['notes'] as String?,
      website: d['website'] as String?,
      source: enumByName(
        SubscriptionSource.values,
        d['source'],
        SubscriptionSource.manual,
      ),
      sourceRef: d['sourceRef'] as String?,
      cancelledOn: LocalDate.tryParse(d['cancelledOn'] as String?),
      pausedOn: LocalDate.tryParse(d['pausedOn'] as String?),
      createdAt: d['createdAt'] is DateTime ? d['createdAt'] as DateTime : null,
      updatedAt: d['updatedAt'] is DateTime ? d['updatedAt'] as DateTime : null,
    );
  }
}
