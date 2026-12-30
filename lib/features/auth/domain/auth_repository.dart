enum SessionKind { demo, owner }

/// A non-secret session descriptor. Tokens and credentials never enter state.
class AuthSession {
  const AuthSession({required this.id, required this.kind});
  final String id;
  final SessionKind kind;
  bool get isDemo => kind == SessionKind.demo;
}

enum AuthIssue {
  unavailable,
  invalidCredentials,
  failed,
  protectionUnavailable,
  invalidPin,
  pinMismatch,
  wrongPin,
  lockedOut,
  biometricCancelled,
  biometricFailed,
}

class AuthFailure implements Exception {
  const AuthFailure(this.issue);
  final AuthIssue issue;
  @override
  String toString() => 'AuthFailure(${issue.name})';
}

/// Must be created by an account authenticator after fresh verification.
/// Production code must bind and consume it in the secure session boundary.
class VerifiedReauth {
  const VerifiedReauth({required this.sessionId, required this.kind});
  final String sessionId;
  final SessionKind kind;

  bool matches(AuthSession session) =>
      sessionId == session.id && kind == session.kind;
}

abstract interface class AuthRepository {
  /// Only return a session if authenticator/storage has verified it. No token.
  Future<AuthSession?> restoreVerifiedSession();

  /// Credentials are passed only for this call. Never log or persist the
  /// password. Implementations must not report owner success without auth.
  Future<AuthSession> signIn({
    required String username,
    required String password,
  });

  Future<AuthSession> startDemo();

  Future<VerifiedReauth> reauthenticate({
    required AuthSession session,
    required String username,
    required String password,
  });

  /// Explicit synthetic operation, permitted only for demo sessions.
  Future<VerifiedReauth> reauthenticateDemo(AuthSession session);

  Future<void> signOut(AuthSession session);
}

abstract interface class PinDraft {}

class PinConfiguration {
  const PinConfiguration({
    this.hasPin = false,
    this.biometricEnabled = false,
    this.remainingAttempts = 5,
    this.retryAt,
  });
  final bool hasPin;
  final bool biometricEnabled;
  final int remainingAttempts;
  final DateTime? retryAt;
}

enum PinCheckStatus { unlocked, wrong, lockedOut }

class PinCheckResult {
  const PinCheckResult(this.status, this.configuration);
  final PinCheckStatus status;
  final PinConfiguration configuration;
}

bool validAppPin(String pin) => RegExp(r'^[0-9]{6}$').hasMatch(pin);

/// Protected-storage boundary. A real implementation must persist only a
/// hardened PIN verifier in platform-protected storage, bind it to a verified
/// owner session, enforce limits and invalidate the biometric grant on reset.
/// A demo backend must explicitly refuse owner sessions.
abstract interface class PinProtectionRepository {
  bool get supportsRealSessions;
  Future<PinConfiguration> configuration(AuthSession session);

  /// Returns an opaque handle; first PIN is never retained in BLoC state.
  Future<PinDraft> begin(AuthSession session, String pin);

  /// Consumes the exact draft. Returns false on mismatch.
  Future<bool> confirm(AuthSession session, PinDraft draft, String pin);
  Future<void> discard(AuthSession session, PinDraft draft);
  Future<PinCheckResult> check(AuthSession session, String pin);

  Future<void> setBiometricEnabled(AuthSession session, bool enabled);

  /// Reset is legal only following a fresh, session-bound reauth.
  Future<void> reset(AuthSession session, VerifiedReauth grant);
  Future<void> clear(AuthSession session);
}

enum BiometricCapability { unavailable, demoOnly }

enum BiometricResult { verified, cancelled, failed }

/// Native Face ID / Touch ID is not yet implemented or claimed.
abstract interface class BiometricRepository {
  Future<BiometricCapability> capability(AuthSession session);
  Future<BiometricResult> authenticate(AuthSession session);
}
