import 'dart:typed_data';

import '../../mobile_scoped/domain/mobile_scoped_repository.dart';
import '../../mobile_scoped/domain/mobile_scoped_conversation_repository.dart';

enum PairingFailureKind {
  invalidEnrollment,
  expiredEnrollment,
  keyUnavailable,
  keyMismatch,
  invalidSignature,
  originMismatch,
  staleGeneration,
  busy,
  unauthorized,
  forbidden,
  notFound,
  conflict,
  rateLimited,
  unavailable,
  network,
  timeout,
  protocol,
  invalidRequest,
  disposed,
}

/// Sanitized failure: never carries challenge, bearer, payload, signature or
/// raw transport exception. POST exchange is never automatically retried.
class PairingFailure implements Exception {
  const PairingFailure(this.kind, {this.statusCode, this.retryAfter});
  final PairingFailureKind kind;
  final int? statusCode;
  final Duration? retryAfter;
  @override
  String toString() => 'PairingFailure(${kind.name}, status: $statusCode)';
}

/// Future native implementation must hold a nonexportable P-256 key and use
/// ECDSA with SHA-256 over these exact bytes, returning canonical ASN.1 DER.
/// No private key leaves the signer. The separate platform lab bridge is disabled.
abstract interface class DeviceKeySigner {
  Future<Uint8List> publicKeySpkiDer();
  Future<Uint8List> signP256Sha256Der(Uint8List exactPayload);
}

/// Default-deny until native key storage and device verification are reviewed.
class UnavailableDeviceKeySigner implements DeviceKeySigner {
  const UnavailableDeviceKeySigner();
  @override
  Future<Uint8List> publicKeySpkiDer() async =>
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
  @override
  Future<Uint8List> signP256Sha256Der(Uint8List exactPayload) async =>
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
}

/// An owner-lab out-of-band envelope. This type is not evidence of human
/// approval. Actual owner-authenticated delivery/UI is not implemented.
/// Explicit expected origin/CA digest and grants come from trusted fixture
/// setup, not from a network discovery or from a PIN.
class PairingEnrollment {
  PairingEnrollment({
    required this.approvedOrigin,
    required this.approvedCaSha256,
    required this.deviceId,
    required this.generation,
    required this.expiresAtUnix,
    required this.bearer,
    required List<int> signingPayload,
    required this.keyFingerprint,
    required List<int> readChatIds,
    required List<int> converseChatIds,
    required this.coreBindingDigest,
  }) : _signingPayload = Uint8List.fromList(signingPayload),
       readChatIds = List.unmodifiable(readChatIds),
       converseChatIds = List.unmodifiable(converseChatIds);
  final Uri approvedOrigin;
  final String approvedCaSha256;
  final String deviceId;
  final int generation, expiresAtUnix;
  final String bearer;
  final Uint8List _signingPayload;

  /// Copy prevents caller/signer mutation of the approved envelope.
  Uint8List get signingPayload => Uint8List.fromList(_signingPayload);
  final String keyFingerprint, coreBindingDigest;
  final List<int> readChatIds, converseChatIds;
}

/// Public non-secret session descriptor. Generation is bound locally by the
/// owner enrollment; v0.4 session responses do not report generation.
class PairedMobileSession {
  const PairedMobileSession({
    required this.deviceId,
    required this.sessionId,
    required this.generation,
    required this.expiresAt,
    this.chatCount,
  });
  final String deviceId, sessionId;
  final int generation;
  final DateTime expiresAt;
  final int? chatCount;
  String get actorId => 'owner-local';
  String get scope => 'chat.read';
}

/// Capability discovery only; no writable conversation client in this slice.
class PairedConversationCapability {
  const PairedConversationCapability({
    required this.chatId,
    required this.canConverse,
    required this.mock,
  });
  final int chatId;
  final bool canConverse, mock;
  bool get actionsAllowed => false;
  int get maxTextChars => 3000;
}

/// Separate v0.4 pairing/read fixture seam; no fallback to v0.1/v0.2 or legacy.
abstract interface class MobilePairingFixtureRepository {
  PairedMobileSession? get activeSession;
  Stream<void> get invalidations;
  Future<PairedMobileSession> exchange(
    PairingEnrollment enrollment, {
    DeviceKeySigner signer = const UnavailableDeviceKeySigner(),
  });
  Future<PairedMobileSession> verifySession();
  Future<List<MobileChat>> listChats();
  Future<MobileMessagePage> loadMessages({
    required int chatId,
    int? before,
    int limit = 60,
  });
  Future<PairedConversationCapability> discoverConversation({
    required int chatId,
  });
  Future<void> revoke();
  void clearLocalSession();
}

/// Isolated v0.5 synthetic text-only capability. Never a production login,
/// legacy chat repository, tool/approval transport or delivery/read receipt.
abstract interface class PairedChatFixtureRepository
    implements MobilePairingFixtureRepository {
  bool get textFixtureEnabled;
  MobileTextTurnIntent prepareTextTurn({
    required int chatId,
    required String text,
  });
  Future<MobileTextTurnSnapshot> submitTextTurn(MobileTextTurnIntent intent);
  Future<MobileTextTurnSnapshot> pollTextTurn(MobileTextTurnIntent intent);
}
