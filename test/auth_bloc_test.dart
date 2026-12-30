import 'package:familiar/features/auth/data/demo_auth_repository.dart';
import 'package:familiar/features/auth/data/demo_pin_protection_repository.dart';
import 'package:familiar/features/auth/domain/auth_repository.dart';
import 'package:familiar/features/auth/presentation/auth_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/auth_fixtures.dart';

const _creds = AuthCredentialsSubmitted(
  username: 'fixture-user',
  password: 'synthetic-only',
);

Future<AuthState> _event(
  AuthBloc bloc,
  AuthEvent event,
  bool Function(AuthState) matches,
) async {
  final next = bloc.stream.firstWhere((state) => !state.busy && matches(state));
  bloc.add(event);
  return next;
}

Future<void> _start(AuthBloc bloc) => _event(
  bloc,
  const AuthStarted(),
  (state) => state.stage == AuthStage.signedOut,
);

Future<void> _demo(AuthBloc bloc) => _event(
  bloc,
  const AuthDemoRequested(),
  (state) => state.stage == AuthStage.pinCreate,
);

Future<void> _createPin(AuthBloc bloc, [String pin = '123456']) async {
  await _event(
    bloc,
    AuthPinSubmitted(pin),
    (state) => state.stage == AuthStage.pinConfirm,
  );
  await _event(
    bloc,
    AuthPinSubmitted(pin),
    (state) => state.stage == AuthStage.unlocked,
  );
}

void main() {
  test(
    'default account authentication stays unavailable and demo entry is explicit',
    () async {
      final bloc = AuthBloc(
        DemoAuthRepository(),
        DemoPinProtectionRepository(),
        UnavailableBiometricRepository(),
      );
      addTearDown(bloc.close);
      await _start(bloc);
      expect(bloc.state.session, isNull);
      final rejected = await _event(
        bloc,
        _creds,
        (state) => state.issue == AuthIssue.unavailable,
      );
      expect(rejected.stage, AuthStage.signedOut);
      expect(rejected.autofillShouldSave, isFalse);
      expect(rejected.autofillRevision, 1);
      await _demo(bloc);
      expect(bloc.state.session?.isDemo, isTrue);
      expect(bloc.state.autofillShouldSave, isFalse);
      expect(bloc.state.configuration.hasPin, isFalse);
      await _event(
        bloc,
        const AuthSkipDemoPin(),
        (state) => state.stage == AuthStage.unlocked,
      );
      expect(bloc.state.configuration.hasPin, isFalse);
    },
  );

  test(
    'verified owner session without protected storage is refused before autofill save',
    () async {
      final auth = VerifiedAuthFixture();
      final bloc = AuthBloc(
        auth,
        DemoPinProtectionRepository(),
        BiometricFixture(),
      );
      addTearDown(bloc.close);
      await _start(bloc);
      final failed = await _event(
        bloc,
        _creds,
        (state) => state.issue == AuthIssue.protectionUnavailable,
      );
      expect(failed.stage, AuthStage.signedOut);
      expect(failed.autofillShouldSave, isFalse);
      expect(auth.signOuts, 1);
      expect(auth.active, isNull);
    },
  );

  test(
    'only verified owner with a protected-storage seam requests autofill save and cannot skip PIN',
    () async {
      final auth = VerifiedAuthFixture()..accept = false;
      final biometrics = BiometricFixture();
      final bloc = AuthBloc(auth, ProtectedPinFixture(), biometrics);
      addTearDown(bloc.close);
      await _start(bloc);
      final rejected = await _event(
        bloc,
        _creds,
        (state) => state.issue == AuthIssue.invalidCredentials,
      );
      expect(rejected.autofillShouldSave, isFalse);
      auth.accept = true;
      final verified = await _event(
        bloc,
        _creds,
        (state) => state.stage == AuthStage.pinCreate,
      );
      expect(verified.autofillShouldSave, isTrue);
      expect(verified.autofillRevision, rejected.autofillRevision + 1);
      expect(verified.session?.kind, SessionKind.owner);
      bloc.add(const AuthSkipDemoPin());
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.stage, AuthStage.pinCreate);
      await _createPin(bloc);
      expect(bloc.state.configuration.hasPin, isTrue);
      expect(bloc.state.canUseDemoBiometrics, isFalse);
      expect(biometrics.capabilityCalls, 0);
      bloc.add(const AuthBiometricsChanged(true));
      await Future<void>.delayed(Duration.zero);
      expect(biometrics.authenticationCalls, 0);
    },
  );

  test(
    'PIN mismatch consumes draft; cancellation does not install PIN',
    () async {
      final bloc = AuthBloc(
        DemoAuthRepository(),
        DemoPinProtectionRepository(),
        BiometricFixture(),
      );
      addTearDown(bloc.close);
      await _start(bloc);
      await _demo(bloc);
      final invalid = await _event(
        bloc,
        const AuthPinSubmitted('123'),
        (state) => state.issue == AuthIssue.invalidPin,
      );
      expect(invalid.stage, AuthStage.pinCreate);
      await _event(
        bloc,
        const AuthPinSubmitted('123456'),
        (state) => state.stage == AuthStage.pinConfirm,
      );
      final mismatch = await _event(
        bloc,
        const AuthPinSubmitted('123457'),
        (state) => state.issue == AuthIssue.pinMismatch,
      );
      expect(mismatch.stage, AuthStage.pinCreate);
      expect(mismatch.configuration.hasPin, isFalse);
      await _event(
        bloc,
        const AuthPinSubmitted('654321'),
        (state) => state.stage == AuthStage.pinConfirm,
      );
      await _event(
        bloc,
        const AuthPinConfirmationCancelled(),
        (state) => state.stage == AuthStage.pinCreate,
      );
      expect(bloc.state.configuration.hasPin, isFalse);
      await _createPin(bloc);
      expect(bloc.state.configuration.hasPin, isTrue);
    },
  );

  test(
    'wrong PIN is rate limited; correct PIN cannot bypass the cooldown',
    () async {
      var now = DateTime.utc(2026, 12, 30);
      final protection = DemoPinProtectionRepository(now: () => now);
      final bloc = AuthBloc(
        DemoAuthRepository(),
        protection,
        UnavailableBiometricRepository(),
      );
      addTearDown(bloc.close);
      await _start(bloc);
      await _demo(bloc);
      await _createPin(bloc);
      await _event(
        bloc,
        const AuthLockRequested(),
        (state) => state.stage == AuthStage.locked,
      );
      for (var index = 1; index <= 5; index++) {
        final result = await _event(
          bloc,
          const AuthPinSubmitted('000000'),
          (state) =>
              state.issue ==
              (index == 5 ? AuthIssue.lockedOut : AuthIssue.wrongPin),
        );
        expect(result.stage, AuthStage.locked);
        expect(result.configuration.remainingAttempts, 5 - index);
      }
      final blocked = await _event(
        bloc,
        const AuthPinSubmitted('123456'),
        (state) => state.issue == AuthIssue.lockedOut,
      );
      expect(blocked.stage, AuthStage.locked);
      expect(blocked.configuration.retryAt, isNotNull);
      now = now.add(const Duration(seconds: 31));
      final unlocked = await _event(
        bloc,
        const AuthPinSubmitted('123456'),
        (state) => state.stage == AuthStage.unlocked,
      );
      expect(unlocked.configuration.remainingAttempts, 5);
    },
  );

  test(
    'background locks a configured demo, resuming does not unlock it',
    () async {
      final bloc = AuthBloc(
        DemoAuthRepository(),
        DemoPinProtectionRepository(),
        UnavailableBiometricRepository(),
      );
      addTearDown(bloc.close);
      await _start(bloc);
      await _demo(bloc);
      await _createPin(bloc);
      await _event(
        bloc,
        const AuthLifecycleChanged(backgrounded: true),
        (state) => state.stage == AuthStage.locked,
      );
      bloc.add(const AuthLifecycleChanged(backgrounded: false));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.stage, AuthStage.locked);
      await _event(
        bloc,
        const AuthPinSubmitted('123456'),
        (state) => state.stage == AuthStage.unlocked,
      );
    },
  );

  test(
    'demo biometric opt-in requires confirmed PIN and cancelled verification never unlocks',
    () async {
      final biometric = BiometricFixture();
      final bloc = AuthBloc(
        DemoAuthRepository(),
        DemoPinProtectionRepository(),
        biometric,
      );
      addTearDown(bloc.close);
      await _start(bloc);
      await _demo(bloc);
      await _event(
        bloc,
        const AuthSkipDemoPin(),
        (state) => state.stage == AuthStage.unlocked,
      );
      bloc.add(const AuthBiometricsChanged(true));
      await Future<void>.delayed(Duration.zero);
      expect(biometric.authenticationCalls, 0);
      expect(bloc.state.configuration.biometricEnabled, isFalse);
      await _event(
        bloc,
        const AuthSetPinRequested(),
        (state) => state.stage == AuthStage.pinCreate,
      );
      await _createPin(bloc);
      expect(bloc.state.canUseDemoBiometrics, isTrue);
      expect(bloc.state.configuration.biometricEnabled, isFalse);
      biometric.result = BiometricResult.cancelled;
      await _event(
        bloc,
        const AuthBiometricsChanged(true),
        (state) => state.issue == AuthIssue.biometricCancelled,
      );
      expect(bloc.state.configuration.biometricEnabled, isFalse);
      biometric.result = BiometricResult.verified;
      await _event(
        bloc,
        const AuthBiometricsChanged(true),
        (state) => state.configuration.biometricEnabled,
      );
      await _event(
        bloc,
        const AuthLockRequested(),
        (state) => state.stage == AuthStage.locked,
      );
      biometric.result = BiometricResult.cancelled;
      final cancelled = await _event(
        bloc,
        const AuthBiometricUnlockRequested(),
        (state) => state.issue == AuthIssue.biometricCancelled,
      );
      expect(cancelled.stage, AuthStage.locked);
      biometric.result = BiometricResult.verified;
      await _event(
        bloc,
        const AuthBiometricUnlockRequested(),
        (state) => state.stage == AuthStage.unlocked,
      );
    },
  );

  test(
    'reset requires fresh demo reauth; cancel retains previous PIN and biometric grant',
    () async {
      final auth = DemoAuthRepository();
      final protection = DemoPinProtectionRepository();
      final bloc = AuthBloc(auth, protection, BiometricFixture());
      addTearDown(bloc.close);
      await _start(bloc);
      await _demo(bloc);
      await _createPin(bloc);
      await _event(
        bloc,
        const AuthBiometricsChanged(true),
        (state) => state.configuration.biometricEnabled,
      );
      await _event(
        bloc,
        const AuthLockRequested(),
        (state) => state.stage == AuthStage.locked,
      );
      await _event(
        bloc,
        const AuthResetPinRequested(),
        (state) => state.stage == AuthStage.reauth,
      );
      final session = bloc.state.session!;
      expect((await protection.configuration(session)).hasPin, isTrue);
      await _event(
        bloc,
        const AuthResetCancelled(),
        (state) => state.stage == AuthStage.locked,
      );
      expect(bloc.state.configuration.biometricEnabled, isTrue);
      await _event(
        bloc,
        const AuthPinSubmitted('123456'),
        (state) => state.stage == AuthStage.unlocked,
      );
      await _event(
        bloc,
        const AuthLockRequested(),
        (state) => state.stage == AuthStage.locked,
      );
      await _event(
        bloc,
        const AuthResetPinRequested(),
        (state) => state.stage == AuthStage.reauth,
      );
      await _event(
        bloc,
        const AuthDemoReauthRequested(),
        (state) => state.stage == AuthStage.pinCreate,
      );
      expect(bloc.state.configuration.hasPin, isFalse);
      expect(bloc.state.configuration.biometricEnabled, isFalse);
      expect(bloc.state.canUseDemoBiometrics, isFalse);
      expect(bloc.state.autofillShouldSave, isFalse);
    },
  );

  test(
    'owner reset rejects a different identity and cannot use synthetic reauth',
    () async {
      final auth = VerifiedAuthFixture();
      final bloc = AuthBloc(auth, ProtectedPinFixture(), BiometricFixture());
      addTearDown(bloc.close);
      await _start(bloc);
      await _event(bloc, _creds, (state) => state.stage == AuthStage.pinCreate);
      await _createPin(bloc);
      await _event(
        bloc,
        const AuthLockRequested(),
        (state) => state.stage == AuthStage.locked,
      );
      await _event(
        bloc,
        const AuthResetPinRequested(),
        (state) => state.stage == AuthStage.reauth,
      );
      bloc.add(const AuthDemoReauthRequested());
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.stage, AuthStage.reauth);
      auth.wrongReauthSession = true;
      final rejected = await _event(
        bloc,
        _creds,
        (state) => state.issue == AuthIssue.invalidCredentials,
      );
      expect(rejected.stage, AuthStage.reauth);
      expect(rejected.configuration.hasPin, isTrue);
      expect(rejected.autofillShouldSave, isFalse);
      auth.wrongReauthSession = false;
      await _event(bloc, _creds, (state) => state.stage == AuthStage.pinCreate);
      expect(bloc.state.configuration.hasPin, isFalse);
      expect(bloc.state.autofillShouldSave, isFalse);
    },
  );

  test(
    'restoring same demo session with PIN starts locked; sign-out clears it',
    () async {
      final auth = DemoAuthRepository();
      final protection = DemoPinProtectionRepository();
      final first = AuthBloc(
        auth,
        protection,
        UnavailableBiometricRepository(),
      );
      await _start(first);
      await _demo(first);
      await _createPin(first);
      final session = first.state.session!;
      await first.close();
      final restored = AuthBloc(
        auth,
        protection,
        UnavailableBiometricRepository(),
      );
      addTearDown(restored.close);
      await _event(
        restored,
        const AuthStarted(),
        (state) => state.stage == AuthStage.locked,
      );
      expect(restored.state.session?.id, session.id);
      await _event(
        restored,
        const AuthSignOutRequested(),
        (state) => state.stage == AuthStage.signedOut,
      );
      expect(await auth.restoreVerifiedSession(), isNull);
      expect((await protection.configuration(session)).hasPin, isFalse);
    },
  );
}
