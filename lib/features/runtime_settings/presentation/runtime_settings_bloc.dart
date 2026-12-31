import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/runtime_settings.dart';

enum RuntimeSettingsOperation {
  switchMode,
  recoverAssistant,
  idleReturn,
  localAsrOptIn,
}

class RuntimeSettingsState {
  const RuntimeSettingsState({
    this.runtime = const RuntimeModeSnapshot(),
    this.localAsr = const LocalAsrSnapshot(),
    this.pending,
    this.targetMode,
    this.failure,
    this.recovery = RuntimeRecovery.none,
  });

  final RuntimeModeSnapshot runtime;
  final LocalAsrSnapshot localAsr;
  final RuntimeSettingsOperation? pending;
  final RuntimeMode? targetMode;
  final RuntimeSettingsFailure? failure;
  final RuntimeRecovery recovery;

  bool get busy => pending != null;
  bool get canEdit => !busy && recovery != RuntimeRecovery.blocked;
  RuntimeCallBlock get callBlock =>
      pending == RuntimeSettingsOperation.switchMode ||
          pending == RuntimeSettingsOperation.recoverAssistant
      ? RuntimeCallBlock.switchingModel
      : recovery == RuntimeRecovery.blocked
      ? RuntimeCallBlock.recoveryBlocked
      : runtime.mode == RuntimeMode.maximum
      ? RuntimeCallBlock.maximumPreview
      : RuntimeCallBlock.disconnected;
}

/// Session-owned demo settings. Route closure/gating fences outstanding replies;
/// a confirmed preview remains available only for the same app session.
class RuntimeSettingsBloc extends Cubit<RuntimeSettingsState> {
  RuntimeSettingsBloc(this._modes, this._asr)
    : super(const RuntimeSettingsState());

  final RuntimeModeRepository _modes;
  final LocalAsrSettingsRepository _asr;
  int _epoch = 0;
  bool _viewOpen = false;

  void openView() {
    if (!isClosed) _viewOpen = true;
  }

  void closeView() {
    if (isClosed) return;
    _viewOpen = false;
    _epoch++;
    emit(
      RuntimeSettingsState(
        runtime: state.runtime,
        localAsr: state.localAsr,
        recovery: state.recovery,
        failure: state.recovery == RuntimeRecovery.blocked
            ? RuntimeSettingsFailure.loadFailedRecoveryBlocked
            : null,
      ),
    );
  }

  Future<void> switchMode(RuntimeMode target) async {
    if (target == state.runtime.mode) return;
    await _run(RuntimeSettingsOperation.switchMode, (prior) async {
      final next = await _modes.switchMode(prior.runtime, target);
      if (next.mode != target ||
          next.idleReturn != prior.runtime.idleReturn ||
          (prior.runtime.checkpoint == RuntimeCheckpoint.none &&
              next.checkpoint != RuntimeCheckpoint.none) ||
          (prior.runtime.checkpoint != RuntimeCheckpoint.none &&
              next.checkpoint != RuntimeCheckpoint.demoSaved)) {
        throw const RuntimeSettingsException(
          RuntimeSettingsFailure.unexpectedReply,
        );
      }
      return RuntimeSettingsState(runtime: next, localAsr: prior.localAsr);
    }, targetMode: target);
  }

  Future<void> recoverAssistant() async {
    if (state.recovery != RuntimeRecovery.blocked) return;
    await _run(RuntimeSettingsOperation.recoverAssistant, (prior) async {
      final next = await _modes.recoverAssistant(prior.runtime);
      if (next.mode != RuntimeMode.assistant ||
          next.idleReturn != prior.runtime.idleReturn ||
          next.checkpoint != prior.runtime.checkpoint) {
        throw const RuntimeSettingsException(
          RuntimeSettingsFailure.unexpectedReply,
        );
      }
      return RuntimeSettingsState(
        runtime: next,
        localAsr: prior.localAsr,
        recovery: RuntimeRecovery.assistantRestored,
      );
    }, targetMode: RuntimeMode.assistant);
  }

  Future<void> setIdleReturn(IdleReturnDelay target) async {
    if (target == state.runtime.idleReturn) return;
    await _run(RuntimeSettingsOperation.idleReturn, (prior) async {
      final next = await _modes.setIdleReturn(prior.runtime, target);
      if (next.idleReturn != target ||
          next.mode != prior.runtime.mode ||
          next.checkpoint != prior.runtime.checkpoint) {
        throw const RuntimeSettingsException(
          RuntimeSettingsFailure.unexpectedReply,
        );
      }
      return RuntimeSettingsState(
        runtime: next,
        localAsr: prior.localAsr,
        recovery: prior.recovery,
      );
    });
  }

  Future<void> setLocalAsrOptIn(bool enabled) async {
    if (enabled == state.localAsr.demoOptIn) return;
    await _run(RuntimeSettingsOperation.localAsrOptIn, (prior) async {
      final next = await _asr.setDemoOptIn(enabled);
      // This feature is intentionally not a platform permission or model-load
      // adapter. Reject any response claiming those capabilities.
      if (next.demoOptIn != enabled ||
          next.availability != LocalAsrAvailability.notBundled ||
          next.permission != LocalAsrPermission.notRequested) {
        throw const RuntimeSettingsException(
          RuntimeSettingsFailure.unexpectedReply,
        );
      }
      return RuntimeSettingsState(
        runtime: prior.runtime,
        localAsr: next,
        recovery: prior.recovery,
      );
    });
  }

  Future<void> _run(
    RuntimeSettingsOperation operation,
    Future<RuntimeSettingsState> Function(RuntimeSettingsState) apply, {
    RuntimeMode? targetMode,
  }) async {
    if (isClosed ||
        !_viewOpen ||
        state.busy ||
        (state.recovery == RuntimeRecovery.blocked &&
            operation != RuntimeSettingsOperation.recoverAssistant)) {
      return;
    }
    final prior = state;
    final epoch = ++_epoch;
    emit(
      RuntimeSettingsState(
        runtime: prior.runtime,
        localAsr: prior.localAsr,
        pending: operation,
        targetMode: targetMode,
        recovery: prior.recovery,
      ),
    );
    try {
      final next = await apply(prior);
      if (_current(epoch)) emit(next);
    } on RuntimeSettingsException catch (error) {
      if (_current(epoch)) _fail(prior, operation, error.failure);
    } catch (_) {
      if (_current(epoch)) {
        _fail(prior, operation, RuntimeSettingsFailure.unavailable);
      }
    }
  }

  void _fail(
    RuntimeSettingsState prior,
    RuntimeSettingsOperation operation,
    RuntimeSettingsFailure reported,
  ) {
    final transition =
        operation == RuntimeSettingsOperation.switchMode ||
        operation == RuntimeSettingsOperation.recoverAssistant;
    final explicitRestored =
        reported == RuntimeSettingsFailure.loadFailedAssistantRestored;
    final explicitBlocked =
        reported == RuntimeSettingsFailure.loadFailedRecoveryBlocked;
    final validTransitionReport =
        transition && (explicitRestored || explicitBlocked);
    if (validTransitionReport && explicitRestored) {
      // Only a typed explicit restoration report can claim this preview mode.
      emit(
        RuntimeSettingsState(
          runtime: prior.runtime.copyWith(mode: RuntimeMode.assistant),
          localAsr: prior.localAsr,
          recovery: RuntimeRecovery.assistantRestored,
          failure: reported,
        ),
      );
    } else {
      emit(
        RuntimeSettingsState(
          runtime: prior.runtime,
          localAsr: prior.localAsr,
          recovery: validTransitionReport && explicitBlocked
              ? RuntimeRecovery.blocked
              : prior.recovery,
          failure:
              !validTransitionReport && (explicitRestored || explicitBlocked)
              ? RuntimeSettingsFailure.unexpectedReply
              : reported,
        ),
      );
    }
  }

  bool _current(int epoch) => !isClosed && _viewOpen && _epoch == epoch;

  @override
  Future<void> close() {
    _viewOpen = false;
    _epoch++;
    return super.close();
  }
}
