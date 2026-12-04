import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../core/utils/local_date.dart';
import '../../receipts/domain/receipt_extraction.dart';

/// The only Gmail scope OneVault ever requests. Read-only: no send, modify
/// or delete access.
const gmailReadonlyScope = 'https://www.googleapis.com/auth/gmail.readonly';

/// Months of mail searched per scan.
const gmailSearchMonths = 12;

/// Gmail search for receipts, renewals and trials in the last 12 months.
String gmailSearchQuery({int months = gmailSearchMonths}) =>
    'newer_than:${months}m -in:chats '
    '(subject:(receipt OR invoice OR subscription OR renewal OR renew OR '
    'renewed OR trial OR membership OR billing OR "payment received" OR '
    '"payment confirmation" OR "your order" OR "thanks for your payment") '
    'OR "free trial" OR "auto-renew" OR "next billing")';

/// A message held in memory only while it is parsed. Never persisted.
class GmailMessage {
  const GmailMessage({
    required this.id,
    required this.senderName,
    required this.senderDomain,
    required this.subject,
    required this.date,
    required this.text,
  });

  final String id;
  final String? senderName;
  final String? senderDomain;
  final String subject;
  final LocalDate? date;

  /// Plain text (decoded and HTML-stripped), truncated. Discarded after
  /// parsing.
  final String text;
}

/// Stable, non-reversible import key for a message, used to avoid importing
/// the same email twice without storing Gmail identifiers.
String gmailSourceRef(String messageId) =>
    'gmail:${sha256.convert(utf8.encode(messageId)).toString().substring(0, 32)}';

enum CandidateStatus { newSubscription, alreadyTracked, priceDiffers }

/// A detected subscription awaiting the user's decision. Holds only the
/// minimum extracted fields (no subject, body or message id).
class GmailCandidate {
  const GmailCandidate({
    required this.sourceRef,
    required this.senderLabel,
    required this.messageDate,
    required this.extraction,
    required this.occurrences,
    this.status = CandidateStatus.newSubscription,
    this.matchedSubscriptionId,
  });

  final String sourceRef;
  final String senderLabel;
  final LocalDate? messageDate;
  final ReceiptExtraction extraction;

  /// How many matching emails were seen for this merchant in the period.
  final int occurrences;
  final CandidateStatus status;
  final String? matchedSubscriptionId;

  String get merchant => extraction.merchant.value ?? senderLabel;

  GmailCandidate withStatus(CandidateStatus s, String? subId) => GmailCandidate(
    sourceRef: sourceRef,
    senderLabel: senderLabel,
    messageDate: messageDate,
    extraction: extraction,
    occurrences: occurrences,
    status: s,
    matchedSubscriptionId: subId,
  );
}

/// Whether a parsed email is worth showing in the review queue: it must
/// look recurring and have an amount or a trial.
bool isImportCandidate(ReceiptExtraction x) =>
    x.looksLikeSubscription &&
    (x.amountMinor.value != null || x.isTrial) &&
    x.merchant.value != null;
