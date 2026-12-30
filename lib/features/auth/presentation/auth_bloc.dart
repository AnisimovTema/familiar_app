import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/auth_repository.dart';

enum AuthStage {
  checking,
  signedOut,
  pinCreate,
  pinConfirm,
  unlocked,
  locked,
  reauth,
}

sealed class AuthEvent {
  const AuthEvent();
}

class AuthStarted extends AuthEvent {
  const AuthStarted();
}

class AuthCredentialsSubmitted extends AuthEvent {
  const AuthCredentialsSubmitted({
    required this.username,
    required this.password,
  });
  final String username;
  final String password;
}

class AuthDemoRequested extends AuthEvent {
  const AuthDemoRequested();
}

class AuthPinSubmitted extends AuthEvent {
  const AuthPinSubmitted(this.pin);
  final String pin;
}

class AuthPinConfirmationCancelled extends AuthEvent {
  const AuthPinConfirmationCancelled();
}

class AuthSkipDemoPin extends AuthEvent {
  const AuthSkipDemoPin();
}

class AuthSetPinRequested extends AuthEvent {
  const AuthSetPinRequested();
}

class AuthLockRequested extends AuthEvent {
  const AuthLockRequested();
}

class AuthLifecycleChanged extends AuthEvent {
  const AuthLifecycleChanged({required this.backgrounded});
  final bool backgrounded;
}

class AuthSignOutRequested extends AuthEvent {
  const AuthSignOutRequested();
}

class AuthResetPinRequested extends AuthEvent {
  const AuthResetPinRequested();
}

class AuthResetCancelled extends AuthEvent {
  const AuthResetCancelled();
}

class AuthDemoReauthRequested extends AuthEvent {
  const AuthDemoReauthRequested();
}

class AuthBiometricsChanged extends AuthEvent {
  const AuthBiometricsChanged(this.enabled);
  final bool enabled;
}

class AuthBiometricUnlockRequested extends AuthEvent {
  const AuthBiometricUnlockRequested();
}

/// Non-secret state: no password, PIN value, token or draft contents.
class AuthState {
  const AuthState({
    this.stage = AuthStage.checking,
    this.session,
    this.busy = false,
    this.configuration = const PinConfiguration(),
    this.biometricCapability = BiometricCapability.unavailable,
    this.issue,
    this.autofillRevision = 0,
    this.autofillShouldSave = false,
  });

  final AuthStage stage;
  final AuthSession? session;
  final bool busy;
  final PinConfiguration configuration;
  final BiometricCapability biometricCapability;
  final AuthIssue? issue;
  final int autofillRevision;
  final bool autofillShouldSave;

  bool get canUseDemoBiometrics =>
      session?.isDemo == true &&
      configuration.hasPin &&
      biometricCapability == BiometricCapability.demoOnly;

  AuthState copyWith({
    AuthStage? stage,
    AuthSession? session,
    bool? busy,
    PinConfiguration? configuration,
    BiometricCapability? biometricCapability,
    AuthIssue? issue,
    int? autofillRevision,
    bool? autofillShouldSave,
  }) => AuthState(
    stage: stage ?? this.stage,
    session: session ?? this.session,
    busy: busy ?? this.busy,
    configuration: configuration ?? this.configuration,
    biometricCapability: biometricCapability ?? this.biometricCapability,
    issue: issue,
    autofillRevision: autofillRevision ?? this.autofillRevision,
    autofillShouldSave: autofillShouldSave ?? this.autofillShouldSave,
  );
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc(this._auth, this._protection, this._biometrics)
    : super(const AuthState()) {
    on<AuthEvent>(_handle);
  }

  final AuthRepository _auth;
  final PinProtectionRepository _protection;
  final BiometricRepository _biometrics;
  PinDraft? _draft;
  bool _backgrounded = false;

  @override
  Future<void> close() async {
    await super.close();
    final session = state.session;
    if (session != null) {
      try {
        await _discardDraft(session);
      } catch (_) {
        // No plaintext draft is retained by this controller.
      }
    }
  }

  Future<void> _handle(AuthEvent event, Emitter<AuthState> emit) async {
    // Backgrounding must be recorded even while a request is awaiting.
    if (event is AuthLifecycleChanged) {
      _backgrounded = event.backgrounded;
      if (_backgrounded &&
          state.stage == AuthStage.unlocked &&
          state.configuration.hasPin) {
        emit(state.copyWith(stage: AuthStage.locked));
      }
      return;
    }
    if (state.busy) return;
    try {
      if (event is AuthStarted && state.stage == AuthStage.checking) {
        emit(state.copyWith(busy: true));
        final restored = await _auth.restoreVerifiedSession();
        if (restored == null) {
          emit(const AuthState(stage: AuthStage.signedOut));
        } else {
          await _enter(restored, emit);
        }
      } else if (event is AuthDemoRequested &&
          state.stage == AuthStage.signedOut) {
        emit(state.copyWith(busy: true));
        final session = await _auth.startDemo();
        if (!session.isDemo) {
          throw const AuthFailure(AuthIssue.failed);
        }
        await _enter(session, emit, finishAutofill: true);
      } else if (event is AuthCredentialsSubmitted &&
          (state.stage == AuthStage.signedOut ||
              state.stage == AuthStage.reauth)) {
        await _credentials(event, emit);
      } else if (event is AuthPinSubmitted) {
        await _pin(event.pin, emit);
      } else if (event is AuthPinConfirmationCancelled &&
          state.stage == AuthStage.pinConfirm) {
        emit(state.copyWith(busy: true));
        await _discardDraft(state.session!);
        emit(state.copyWith(stage: AuthStage.pinCreate, busy: false));
      } else if (event is AuthSkipDemoPin &&
          state.stage == AuthStage.pinCreate &&
          state.session?.isDemo == true &&
          !state.configuration.hasPin) {
        emit(state.copyWith(stage: AuthStage.unlocked));
      } else if (event is AuthSetPinRequested &&
          state.stage == AuthStage.unlocked &&
          state.session?.isDemo == true &&
          !state.configuration.hasPin) {
        emit(state.copyWith(stage: AuthStage.pinCreate));
      } else if (event is AuthLockRequested &&
          state.stage == AuthStage.unlocked &&
          state.configuration.hasPin) {
        emit(state.copyWith(stage: AuthStage.locked));
      } else if (event is AuthResetPinRequested &&
          state.stage == AuthStage.locked &&
          state.configuration.hasPin) {
        emit(state.copyWith(stage: AuthStage.reauth));
      } else if (event is AuthResetCancelled &&
          state.stage == AuthStage.reauth) {
        emit(state.copyWith(stage: AuthStage.locked));
      } else if (event is AuthDemoReauthRequested &&
          state.stage == AuthStage.reauth &&
          state.session?.isDemo == true) {
        emit(state.copyWith(busy: true));
        final session = state.session!;
        final grant = await _auth.reauthenticateDemo(session);
        await _reset(session, grant, emit);
      } else if (event is AuthBiometricsChanged) {
        await _setBiometrics(event.enabled, emit);
      } else if (event is AuthBiometricUnlockRequested) {
        await _unlockBiometrics(emit);
      } else if (event is AuthSignOutRequested && state.session != null) {
        await _signOut(emit);
      }
    } on AuthFailure catch (failure) {
      _fail(emit, failure.issue, event);
    } catch (_) {
      _fail(emit, AuthIssue.failed, event);
    }
  }

  void _fail(Emitter<AuthState> emit, AuthIssue issue, AuthEvent event) {
    final finish =
        event is AuthCredentialsSubmitted || event is AuthDemoRequested;
    if (state.stage == AuthStage.checking ||
        state.stage == AuthStage.signedOut) {
      emit(
        AuthState(
          stage: AuthStage.signedOut,
          issue: issue,
          autofillRevision: state.autofillRevision + (finish ? 1 : 0),
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        busy: false,
        issue: issue,
        autofillRevision: state.autofillRevision + (finish ? 1 : 0),
        autofillShouldSave: finish ? false : state.autofillShouldSave,
      ),
    );
  }

  Future<void> _enter(
    AuthSession session,
    Emitter<AuthState> emit, {
    bool finishAutofill = false,
    bool verifiedOwner = false,
  }) async {
    if (session.id.isEmpty ||
        (!session.isDemo && !_protection.supportsRealSessions)) {
      // Refuse to retain an account session without protected local storage.
      await _auth.signOut(session);
      throw const AuthFailure(AuthIssue.protectionUnavailable);
    }
    PinConfiguration configuration;
    BiometricCapability capability;
    try {
      configuration = await _protection.configuration(session);
      capability = await _capability(session, configuration);
    } catch (_) {
      await _auth.signOut(session);
      rethrow;
    }
    emit(
      AuthState(
        stage: configuration.hasPin ? AuthStage.locked : AuthStage.pinCreate,
        session: session,
        configuration: configuration,
        biometricCapability: capability,
        autofillRevision: state.autofillRevision + (finishAutofill ? 1 : 0),
        // A server-verified owner session with a protected-storage backend is
        // the only event allowed to request a password-manager save.
        autofillShouldSave: finishAutofill && verifiedOwner && !session.isDemo,
      ),
    );
  }

  Future<void> _credentials(
    AuthCredentialsSubmitted event,
    Emitter<AuthState> emit,
  ) async {
    final username = event.username.trim();
    if (username.isEmpty ||
        username.length > 254 ||
        event.password.isEmpty ||
        event.password.length > 1024) {
      throw const AuthFailure(AuthIssue.invalidCredentials);
    }
    final session = state.session;
    emit(state.copyWith(busy: true));
    if (state.stage == AuthStage.reauth && session != null) {
      final grant = await _auth.reauthenticate(
        session: session,
        username: username,
        password: event.password,
      );
      await _reset(session, grant, emit, finishAutofill: true);
    } else {
      final authenticated = await _auth.signIn(
        username: username,
        password: event.password,
      );
      if (authenticated.isDemo) {
        await _auth.signOut(authenticated);
        throw const AuthFailure(AuthIssue.invalidCredentials);
      }
      await _enter(
        authenticated,
        emit,
        finishAutofill: true,
        verifiedOwner: true,
      );
    }
  }

  Future<BiometricCapability> _capability(
    AuthSession session,
    PinConfiguration configuration,
  ) async {
    // Native biometric authorization is not implemented. Even an injected
    // synthetic verifier must never authenticate an owner session.
    if (!session.isDemo || !configuration.hasPin) {
      return BiometricCapability.unavailable;
    }
    return _biometrics.capability(session);
  }

  Future<void> _pin(String pin, Emitter<AuthState> emit) async {
    final session = state.session;
    if (session == null ||
        !const [
          AuthStage.pinCreate,
          AuthStage.pinConfirm,
          AuthStage.locked,
        ].contains(state.stage)) {
      return;
    }
    if (!validAppPin(pin)) throw const AuthFailure(AuthIssue.invalidPin);
    final stage = state.stage;
    emit(state.copyWith(busy: true));
    if (stage == AuthStage.pinCreate) {
      await _discardDraft(session);
      _draft = await _protection.begin(session, pin);
      emit(state.copyWith(stage: AuthStage.pinConfirm, busy: false));
      return;
    }
    if (stage == AuthStage.pinConfirm) {
      final draft = _draft;
      _draft = null;
      if (draft == null) {
        emit(
          state.copyWith(
            stage: AuthStage.pinCreate,
            busy: false,
            issue: AuthIssue.failed,
          ),
        );
        return;
      }
      final confirmed = await _protection.confirm(session, draft, pin);
      if (!confirmed) {
        emit(
          state.copyWith(
            stage: AuthStage.pinCreate,
            busy: false,
            issue: AuthIssue.pinMismatch,
          ),
        );
        return;
      }
      final configuration = await _protection.configuration(session);
      if (!configuration.hasPin) throw const AuthFailure(AuthIssue.failed);
      final capability = await _capability(session, configuration);
      emit(
        state.copyWith(
          stage: _backgrounded ? AuthStage.locked : AuthStage.unlocked,
          configuration: configuration,
          biometricCapability: capability,
          busy: false,
        ),
      );
      return;
    }
    final result = await _protection.check(session, pin);
    if (result.status == PinCheckStatus.unlocked &&
        result.configuration.hasPin) {
      emit(
        state.copyWith(
          stage: _backgrounded ? AuthStage.locked : AuthStage.unlocked,
          configuration: result.configuration,
          busy: false,
        ),
      );
    } else {
      emit(
        state.copyWith(
          configuration: result.configuration,
          busy: false,
          issue: result.status == PinCheckStatus.lockedOut
              ? AuthIssue.lockedOut
              : AuthIssue.wrongPin,
        ),
      );
    }
  }

  Future<void> _discardDraft(AuthSession session) async {
    final draft = _draft;
    _draft = null;
    if (draft != null) await _protection.discard(session, draft);
  }

  Future<void> _reset(
    AuthSession session,
    VerifiedReauth grant,
    Emitter<AuthState> emit, {
    bool finishAutofill = false,
  }) async {
    if (!grant.matches(session)) {
      throw const AuthFailure(AuthIssue.invalidCredentials);
    }
    await _discardDraft(session);
    await _protection.reset(session, grant);
    final configuration = await _protection.configuration(session);
    if (configuration.hasPin || configuration.biometricEnabled) {
      throw const AuthFailure(AuthIssue.failed);
    }
    emit(
      state.copyWith(
        stage: AuthStage.pinCreate,
        busy: false,
        configuration: configuration,
        biometricCapability: BiometricCapability.unavailable,
        autofillRevision: state.autofillRevision + (finishAutofill ? 1 : 0),
        autofillShouldSave: false,
      ),
    );
  }

  Future<void> _setBiometrics(bool enabled, Emitter<AuthState> emit) async {
    if (state.stage != AuthStage.unlocked ||
        !state.canUseDemoBiometrics ||
        enabled == state.configuration.biometricEnabled) {
      return;
    }
    final session = state.session!;
    emit(state.copyWith(busy: true));
    if (enabled) {
      final result = await _biometrics.authenticate(session);
      if (result != BiometricResult.verified) {
        emit(state.copyWith(busy: false, issue: _biometricIssue(result)));
        return;
      }
      // A background lifecycle transition may have locked the session.
      if (_backgrounded || state.stage != AuthStage.unlocked) {
        emit(state.copyWith(busy: false));
        return;
      }
    }
    await _protection.setBiometricEnabled(session, enabled);
    emit(
      state.copyWith(
        configuration: await _protection.configuration(session),
        busy: false,
      ),
    );
  }

  Future<void> _unlockBiometrics(Emitter<AuthState> emit) async {
    if (state.stage != AuthStage.locked ||
        !state.canUseDemoBiometrics ||
        !state.configuration.biometricEnabled ||
        state.configuration.retryAt != null) {
      return;
    }
    final session = state.session!;
    emit(state.copyWith(busy: true));
    final result = await _biometrics.authenticate(session);
    if (result == BiometricResult.verified && !_backgrounded) {
      emit(state.copyWith(stage: AuthStage.unlocked, busy: false));
    } else {
      emit(
        state.copyWith(
          busy: false,
          issue: result == BiometricResult.verified
              ? null
              : _biometricIssue(result),
        ),
      );
    }
  }

  AuthIssue _biometricIssue(BiometricResult result) =>
      result == BiometricResult.cancelled
      ? AuthIssue.biometricCancelled
      : AuthIssue.biometricFailed;

  Future<void> _signOut(Emitter<AuthState> emit) async {
    final session = state.session!;
    // Hide session content before any storage/network work.
    emit(state.copyWith(stage: AuthStage.locked, busy: true));
    await _discardDraft(session);
    await _auth.signOut(session);
    await _protection.clear(session);
    emit(
      AuthState(
        stage: AuthStage.signedOut,
        autofillRevision: state.autofillRevision + 1,
      ),
    );
  }
}
