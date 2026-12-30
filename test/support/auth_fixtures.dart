import 'package:familiar/features/auth/data/demo_auth_repository.dart';
import 'package:familiar/features/auth/data/demo_pin_protection_repository.dart';
import 'package:familiar/features/auth/domain/auth_repository.dart';

/// Test-only authenticator. No network, actual identity or tokens.
class VerifiedAuthFixture implements AuthRepository {
  final demo = DemoAuthRepository();
  bool accept = true;
  bool wrongReauthSession = false;
  int signOuts = 0;
  AuthSession? active;

  @override
  Future<AuthSession?> restoreVerifiedSession() async => active;

  @override
  Future<AuthSession> signIn({
    required String username,
    required String password,
  }) async {
    if (!accept) throw const AuthFailure(AuthIssue.invalidCredentials);
    return active = const AuthSession(
      id: 'test-owner-session',
      kind: SessionKind.owner,
    );
  }

  @override
  Future<AuthSession> startDemo() => demo.startDemo();

  @override
  Future<VerifiedReauth> reauthenticate({
    required AuthSession session,
    required String username,
    required String password,
  }) async {
    if (!accept) throw const AuthFailure(AuthIssue.invalidCredentials);
    return VerifiedReauth(
      sessionId: wrongReauthSession ? 'another-owner' : session.id,
      kind: session.kind,
    );
  }

  @override
  Future<VerifiedReauth> reauthenticateDemo(AuthSession session) =>
      demo.reauthenticateDemo(session);

  @override
  Future<void> signOut(AuthSession session) async {
    signOuts++;
    if (session.isDemo) {
      await demo.signOut(session);
    } else {
      active = null;
    }
  }
}

/// Test-only seam standing in for future protected storage. Deliberately
/// backed by volatile fixture state, never linked by the shipped app.
class ProtectedPinFixture implements PinProtectionRepository {
  final _delegate = DemoPinProtectionRepository();

  AuthSession _fixture(AuthSession session) =>
      AuthSession(id: session.id, kind: SessionKind.demo);

  @override
  bool get supportsRealSessions => true;

  @override
  Future<PinConfiguration> configuration(AuthSession session) =>
      _delegate.configuration(_fixture(session));

  @override
  Future<PinDraft> begin(AuthSession session, String pin) =>
      _delegate.begin(_fixture(session), pin);

  @override
  Future<bool> confirm(AuthSession session, PinDraft draft, String pin) =>
      _delegate.confirm(_fixture(session), draft, pin);

  @override
  Future<void> discard(AuthSession session, PinDraft draft) =>
      _delegate.discard(_fixture(session), draft);

  @override
  Future<PinCheckResult> check(AuthSession session, String pin) =>
      _delegate.check(_fixture(session), pin);

  @override
  Future<void> setBiometricEnabled(AuthSession session, bool enabled) =>
      _delegate.setBiometricEnabled(_fixture(session), enabled);

  @override
  Future<void> reset(AuthSession session, VerifiedReauth grant) async {
    if (!grant.matches(session)) {
      throw const AuthFailure(AuthIssue.invalidCredentials);
    }
    final demoSession = _fixture(session);
    await _delegate.reset(
      demoSession,
      VerifiedReauth(sessionId: demoSession.id, kind: SessionKind.demo),
    );
  }

  @override
  Future<void> clear(AuthSession session) => _delegate.clear(_fixture(session));
}

class BiometricFixture implements BiometricRepository {
  BiometricResult result = BiometricResult.verified;
  int capabilityCalls = 0;
  int authenticationCalls = 0;

  @override
  Future<BiometricCapability> capability(AuthSession session) async {
    capabilityCalls++;
    return BiometricCapability.demoOnly;
  }

  @override
  Future<BiometricResult> authenticate(AuthSession session) async {
    authenticationCalls++;
    return result;
  }
}
