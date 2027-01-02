import 'incoming_call_review.dart';
import 'call_decision_outbox.dart';

/// Presentation-only fixture. Neither permission nor provider is queried here.
enum IncomingNotificationPreference { notConfigured, off, requested }

enum IncomingNotificationPermission {
  notChecked,
  unavailable,
  notDetermined,
  denied,
  authorized,
  limited,
}

/// No ready value: this fixture has no authenticated delivery receipt.
enum IncomingNotificationProvider {
  notConfigured,
  unknown,
  offline,
  unverified,
}

final class IncomingNotificationStatus {
  const IncomingNotificationStatus({
    this.preference = IncomingNotificationPreference.notConfigured,
    this.permission = IncomingNotificationPermission.notChecked,
    this.provider = IncomingNotificationProvider.notConfigured,
    this.review = IncomingCallReviewPhase.disabled,
    this.decision,
  });

  final IncomingNotificationPreference preference;
  final IncomingNotificationPermission permission;
  final IncomingNotificationProvider provider;
  final IncomingCallReviewPhase review;
  final CallIntentStatus? decision;
  bool get mediaConnected => false;

  // Deliberately impossible in this dormant presentation fixture. A later
  // verified provider contract must be designed independently.
  bool get incomingCallsAvailable => false;
}
