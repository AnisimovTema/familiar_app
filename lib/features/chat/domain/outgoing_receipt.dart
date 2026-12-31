import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Separate from ChatDeliveryState, which describes turn/generation lifecycle.
/// A locally queued row, persisted row, successful answer, history or SSE is
/// NOT a delivered/read acknowledgement.
enum OutgoingStatusKind {
  sending,
  accepted,
  unknown,
  sendFailed,
  delivered,
  read,
}

enum OutgoingReceiptOrigin { synthetic, authenticated }

class OutgoingStatus {
  const OutgoingStatus(this.kind, {this.origin});
  final OutgoingStatusKind kind;
  final OutgoingReceiptOrigin? origin;
  bool get synthetic => origin == OutgoingReceiptOrigin.synthetic;
  int get checkCount => origin == null
      ? 0
      : switch (kind) {
          OutgoingStatusKind.delivered => 1,
          OutgoingStatusKind.read => 2,
          _ => 0,
        };
}

/// Client-side correlation requirement, NOT an invented Core wire schema.
/// Future equivalent fields must come from the authenticated scoped transport
/// and actual recipient proof, never from a chat/session supplied by UI.
class OutgoingReceiptScope {
  const OutgoingReceiptScope({
    required this.actorId,
    required this.deviceId,
    required this.sessionId,
    required this.generation,
    required this.grantEpoch,
    required this.recipientId,
  });
  final String actorId, deviceId, sessionId, recipientId;
  final int generation, grantEpoch;
  bool get valid =>
      [
        actorId,
        deviceId,
        sessionId,
        recipientId,
      ].every((v) => v.isNotEmpty && v.length <= 128) &&
      generation > 0 &&
      generation <= 9007199254740991 &&
      grantEpoch >= 0 &&
      grantEpoch <= 9007199254740991;
  @override
  bool operator ==(Object other) =>
      other is OutgoingReceiptScope &&
      other.actorId == actorId &&
      other.deviceId == deviceId &&
      other.sessionId == sessionId &&
      other.generation == generation &&
      other.grantEpoch == grantEpoch &&
      other.recipientId == recipientId;
  @override
  int get hashCode => Object.hash(
    actorId,
    deviceId,
    sessionId,
    generation,
    grantEpoch,
    recipientId,
  );
}

/// Nullable immutable milestone timestamps from an explicit recipient receipt.
/// This is only data until the exact injected verifier authenticates it.
class OutgoingReceiptEvidence {
  const OutgoingReceiptEvidence({
    required this.scope,
    required this.chatId,
    required this.turnId,
    required this.messageId,
    required this.inputDigest,
    this.acceptedAt,
    this.deliveredAt,
    this.readAt,
    this.recipientAckSupported = false,
  });
  final OutgoingReceiptScope scope;
  final String chatId, turnId, messageId, inputDigest;
  final int? acceptedAt, deliveredAt, readAt;
  final bool recipientAckSupported;
  bool get valid {
    bool time(int? value) =>
        value == null || (value >= 0 && value <= 253402300799);
    if (!scope.valid ||
        [chatId, turnId, messageId].any((v) => v.isEmpty || v.length > 128) ||
        RegExp(r'^[a-f0-9]{64}$').stringMatch(inputDigest) != inputDigest ||
        !time(acceptedAt) ||
        !time(deliveredAt) ||
        !time(readAt)) {
      return false;
    }
    if (deliveredAt != null &&
        (!recipientAckSupported ||
            acceptedAt == null ||
            deliveredAt! < acceptedAt!)) {
      return false;
    }
    if (readAt != null && (deliveredAt == null || readAt! < deliveredAt!)) {
      return false;
    }
    return acceptedAt != null;
  }
}

/// The app has NO authenticated receipt verifier today. A future adapter must
/// validate current authority, exact recipient proof, scope and revocation,
/// then expose a projection through this seam. A boolean in a response or
/// model-generated receipt is not a verifier. Only the explicit synthetic
/// fixture is currently wired, in demo sessions.
abstract interface class OutgoingReceiptVerifier {
  OutgoingReceiptScope get scope;
  OutgoingReceiptOrigin get origin;
  bool verify(OutgoingReceiptEvidence evidence);
}

String outgoingInputDigest(String text) =>
    sha256.convert(utf8.encode(text)).toString();

/// Per-turn immutable reducer. Accepted user row is bound by the existing
/// transport's stable persisted-row contract, not by an assistant response.
/// Checks require exact authenticated evidence or explicitly synthetic proof.
class OutgoingReceiptLedger {
  const OutgoingReceiptLedger._({
    required this.chatId,
    required this.turnId,
    required this.optimisticId,
    required this.inputDigest,
    required this.scope,
    required this.expectedOrigin,
    required this.status,
    this.acceptedMessageId,
    this.acceptedAt,
    this.deliveredAt,
    this.readAt,
  });
  factory OutgoingReceiptLedger.start({
    required String chatId,
    required String turnId,
    required String optimisticId,
    required String text,
    OutgoingReceiptVerifier? verifier,
  }) {
    OutgoingReceiptScope? boundScope;
    OutgoingReceiptOrigin? origin;
    // Missing, revoked or unavailable authority is never a transport failure
    // or permission to infer a receipt from the ongoing send.
    try {
      final candidate = verifier?.scope;
      if (candidate != null && candidate.valid) {
        boundScope = candidate;
        origin = verifier!.origin;
      }
    } catch (_) {
      boundScope = null;
      origin = null;
    }
    return OutgoingReceiptLedger._(
      chatId: chatId,
      turnId: turnId,
      optimisticId: optimisticId,
      inputDigest: outgoingInputDigest(text),
      scope: boundScope,
      expectedOrigin: origin,
      status: const OutgoingStatus(OutgoingStatusKind.sending),
    );
  }
  final String chatId, turnId, optimisticId, inputDigest;
  final OutgoingReceiptScope? scope;
  final OutgoingReceiptOrigin? expectedOrigin;
  final OutgoingStatus status;
  final String? acceptedMessageId;
  final int? acceptedAt, deliveredAt, readAt;
  String get rowId => acceptedMessageId ?? optimisticId;

  OutgoingReceiptLedger _copy({
    required OutgoingStatus status,
    String? messageId,
    int? accepted,
    int? delivered,
    int? read,
  }) => OutgoingReceiptLedger._(
    chatId: chatId,
    turnId: turnId,
    optimisticId: optimisticId,
    inputDigest: inputDigest,
    scope: scope,
    expectedOrigin: expectedOrigin,
    status: status,
    acceptedMessageId: messageId ?? acceptedMessageId,
    acceptedAt: accepted ?? acceptedAt,
    deliveredAt: delivered ?? deliveredAt,
    readAt: read ?? readAt,
  );

  OutgoingReceiptLedger bindPersistedRow(String id) {
    if (id.isEmpty || id.length > 128 || acceptedMessageId != null) return this;
    // A local optimistic ID reused by a fixture is not a real stored row.
    // Only the explicit demo verifier may label its synthetic acceptance.
    final known =
        id != optimisticId || expectedOrigin == OutgoingReceiptOrigin.synthetic;
    return _copy(
      status: known
          ? OutgoingStatus(
              OutgoingStatusKind.accepted,
              origin: expectedOrigin == OutgoingReceiptOrigin.synthetic
                  ? expectedOrigin
                  : null,
            )
          : status,
      messageId: id,
    );
  }

  OutgoingReceiptLedger observe(
    OutgoingReceiptEvidence evidence,
    OutgoingReceiptVerifier? verifier,
  ) {
    if (verifier == null ||
        scope == null ||
        acceptedMessageId == null ||
        !scope!.valid ||
        evidence.scope != scope ||
        evidence.chatId != chatId ||
        evidence.turnId != turnId ||
        evidence.messageId != acceptedMessageId ||
        evidence.inputDigest != inputDigest ||
        !evidence.valid) {
      return this;
    }
    // Snapshot milestones never regress or change once observed. A stale or
    // conflicting snapshot cannot override a more advanced exact receipt.
    if ((acceptedAt != null && evidence.acceptedAt != acceptedAt) ||
        (deliveredAt != null && evidence.deliveredAt != deliveredAt) ||
        (readAt != null && evidence.readAt != readAt)) {
      return this;
    }
    if (acceptedAt == evidence.acceptedAt &&
        deliveredAt == evidence.deliveredAt &&
        readAt == evidence.readAt) {
      return this;
    }
    try {
      if (verifier.scope != scope ||
          verifier.origin != expectedOrigin ||
          !verifier.verify(evidence) ||
          verifier.scope != scope ||
          verifier.origin != expectedOrigin) {
        return this;
      }
      final kind = evidence.readAt != null
          ? OutgoingStatusKind.read
          : evidence.deliveredAt != null
          ? OutgoingStatusKind.delivered
          : OutgoingStatusKind.accepted;
      return _copy(
        status: OutgoingStatus(kind, origin: expectedOrigin),
        accepted: evidence.acceptedAt,
        delivered: evidence.deliveredAt,
        read: evidence.readAt,
      );
    } catch (_) {
      return this;
    }
  }

  /// A transport/generation failure or terminal answer is not an ack. Preserve
  /// verified receipts/known stored acceptance; timeout/unknown never checks.
  OutgoingReceiptLedger finish({bool explicitSendFailure = false}) {
    if (status.kind != OutgoingStatusKind.sending) return this;
    return _copy(
      status: OutgoingStatus(
        explicitSendFailure
            ? OutgoingStatusKind.sendFailed
            : OutgoingStatusKind.unknown,
      ),
    );
  }
}
