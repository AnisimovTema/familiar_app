/// Local preview settings. This contract does not authorize or control Core.
enum RuntimeMode { assistant, maximum }

enum IdleReturnDelay {
  fiveMinutes(Duration(minutes: 5)),
  tenMinutes(Duration(minutes: 10)),
  fifteenMinutes(Duration(minutes: 15)),
  thirtyMinutes(Duration(minutes: 30)),
  disabled(null);

  const IdleReturnDelay(this.duration);
  final Duration? duration;
}

/// These are explicitly synthetic demonstrations, not real active jobs or
/// verified durable checkpoint receipts.
enum RuntimeCheckpoint { none, demoActiveJob, demoSaved }

enum RuntimeCallBlock {
  disconnected,
  switchingModel,
  maximumPreview,
  recoveryBlocked,
}

enum RuntimeRecovery { none, assistantRestored, blocked }

class RuntimeModeSnapshot {
  const RuntimeModeSnapshot({
    this.mode = RuntimeMode.assistant,
    this.idleReturn = IdleReturnDelay.tenMinutes,
    this.checkpoint = RuntimeCheckpoint.demoActiveJob,
  });

  final RuntimeMode mode;
  final IdleReturnDelay idleReturn;
  final RuntimeCheckpoint checkpoint;

  RuntimeModeSnapshot copyWith({
    RuntimeMode? mode,
    IdleReturnDelay? idleReturn,
    RuntimeCheckpoint? checkpoint,
  }) => RuntimeModeSnapshot(
    mode: mode ?? this.mode,
    idleReturn: idleReturn ?? this.idleReturn,
    checkpoint: checkpoint ?? this.checkpoint,
  );
}

enum LocalAsrAvailability { notBundled, unavailable, ready }

enum LocalAsrPermission { notRequested, denied, granted, unavailable }

/// The demo preference is not a microphone permission or evidence of a loaded
/// ASR model. There is deliberately no capture/start operation in this port.
class LocalAsrSnapshot {
  const LocalAsrSnapshot({
    this.demoOptIn = false,
    this.availability = LocalAsrAvailability.notBundled,
    this.permission = LocalAsrPermission.notRequested,
  });

  final bool demoOptIn;
  final LocalAsrAvailability availability;
  final LocalAsrPermission permission;
}

enum RuntimeSettingsFailure {
  unavailable,
  unexpectedReply,
  loadFailedAssistantRestored,
  loadFailedRecoveryBlocked,
}

class RuntimeSettingsException implements Exception {
  const RuntimeSettingsException(this.failure);
  final RuntimeSettingsFailure failure;
}

/// A future Core adapter must use its own verified scoped authorization.
/// The current app injects only the synthetic implementation.
abstract interface class RuntimeModeRepository {
  Future<RuntimeModeSnapshot> switchMode(
    RuntimeModeSnapshot current,
    RuntimeMode target,
  );

  /// Explicit retry after a backend-reported blocked recovery. A successful
  /// result must report Assistant restored; never infer this from a failed load.
  Future<RuntimeModeSnapshot> recoverAssistant(RuntimeModeSnapshot current);

  Future<RuntimeModeSnapshot> setIdleReturn(
    RuntimeModeSnapshot current,
    IdleReturnDelay target,
  );
}

/// A separate future platform capability/permission adapter. The preview
/// supports only a local opt-in preference; it never asks the OS for access.
abstract interface class LocalAsrSettingsRepository {
  Future<LocalAsrSnapshot> setDemoOptIn(bool enabled);
}
