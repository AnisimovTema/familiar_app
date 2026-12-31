import '../../mobile_scoped/domain/mobile_scoped_repository.dart';
import '../domain/mobile_pairing.dart';
import 'request_key_lease_codec.dart';
import 'request_proof_codec.dart';

/// No bearer or private key in review or UI state. Construct from a plan and
/// independently trusted binding; validation alone does not grant real owner
/// authority. Native production remains unavailable.
final class DelegatedReadReview {
  DelegatedReadReview({
    required RequestKeyLeasePlan plan,
    required RequestProofBinding binding,
    required String enrollmentFingerprint,
    required int nowUnix,
  }) : deviceId = binding.deviceId,
       sessionId = binding.sessionId,
       generation = binding.generation,
       requestFingerprint = binding.keyFingerprint,
       digest = plan.digest,
       expiresAt = binding.authorizationExpiresAt,
       readChatIds = Set.unmodifiable(binding.readChatIds) {
    plan.validate(binding, enrollmentFingerprint, nowUnix);
  }

  final String deviceId, sessionId, requestFingerprint, digest;
  final int generation, expiresAt;
  final Set<int> readChatIds;
}

/// Trusted host-injected, one-purpose read/revoke only. The default has no
/// implementation; no account, token import, fallback or generic signing.
abstract interface class DelegatedReadLabPort {
  DelegatedReadReview? get review;
  Future<DelegatedReadTransport> openApproved(DelegatedReadReview exactReview);
  void invalidate();
}

abstract interface class DelegatedReadTransport {
  bool get isOpen;
  Stream<void> get invalidations;
  Future<PairedMobileSession> verifySession();
  Future<MobileMessagePage> loadMessages(int chatId);
  Future<void> revoke();
  void close();
}

final class UnavailableDelegatedReadLabPort implements DelegatedReadLabPort {
  const UnavailableDelegatedReadLabPort();
  @override
  DelegatedReadReview? get review => null;
  @override
  Future<DelegatedReadTransport> openApproved(
    DelegatedReadReview exactReview,
  ) async => throw const PairingFailure(PairingFailureKind.unavailable);
  @override
  void invalidate() {}
}
