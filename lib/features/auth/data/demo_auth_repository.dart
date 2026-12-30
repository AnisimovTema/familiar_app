import '../../chat/domain/chat_client_id.dart';
import '../domain/auth_repository.dart';

/// Deliberately offline. Sign-in never accepts actual credentials. Explicit
/// demo entry is a synthetic session with no owner token or server authority.
class DemoAuthRepository implements AuthRepository {
  AuthSession? _active;

  @override
  Future<AuthSession?> restoreVerifiedSession() async => _active;

  @override
  Future<AuthSession> signIn({
    required String username,
    required String password,
  }) async => throw const AuthFailure(AuthIssue.unavailable);

  @override
  Future<AuthSession> startDemo() async =>
      _active = AuthSession(id: newChatClientId(), kind: SessionKind.demo);

  @override
  Future<VerifiedReauth> reauthenticate({
    required AuthSession session,
    required String username,
    required String password,
  }) async => throw const AuthFailure(AuthIssue.unavailable);

  @override
  Future<VerifiedReauth> reauthenticateDemo(AuthSession session) async {
    if (!session.isDemo || _active?.id != session.id) {
      throw const AuthFailure(AuthIssue.invalidCredentials);
    }
    return VerifiedReauth(sessionId: session.id, kind: SessionKind.demo);
  }

  @override
  Future<void> signOut(AuthSession session) async {
    if (_active?.id == session.id) _active = null;
  }
}

/// Explicitly unavailable in the shipped demo. No native calls or simulated
/// success presented to a user as Face ID / Touch ID.
class UnavailableBiometricRepository implements BiometricRepository {
  @override
  Future<BiometricCapability> capability(AuthSession session) async =>
      BiometricCapability.unavailable;

  @override
  Future<BiometricResult> authenticate(AuthSession session) async =>
      BiometricResult.failed;
}
