import '../domain/runtime_settings.dart';

/// Stateless deterministic preview: closing a view drops its pending result.
/// No model, job, timer, Core request or hardware permission is touched.
class DemoRuntimeModeRepository implements RuntimeModeRepository {
  const DemoRuntimeModeRepository({
    this.delay = const Duration(milliseconds: 300),
  });

  final Duration delay;

  @override
  Future<RuntimeModeSnapshot> switchMode(
    RuntimeModeSnapshot current,
    RuntimeMode target,
  ) async {
    await Future<void>.delayed(delay);
    return current.copyWith(
      mode: target,
      checkpoint: current.checkpoint == RuntimeCheckpoint.none
          ? RuntimeCheckpoint.none
          : RuntimeCheckpoint.demoSaved,
    );
  }

  @override
  Future<RuntimeModeSnapshot> recoverAssistant(
    RuntimeModeSnapshot current,
  ) async {
    await Future<void>.delayed(delay);
    return current.copyWith(mode: RuntimeMode.assistant);
  }

  @override
  Future<RuntimeModeSnapshot> setIdleReturn(
    RuntimeModeSnapshot current,
    IdleReturnDelay target,
  ) async {
    return current.copyWith(idleReturn: target);
  }
}

class DemoLocalAsrSettingsRepository implements LocalAsrSettingsRepository {
  const DemoLocalAsrSettingsRepository();

  @override
  Future<LocalAsrSnapshot> setDemoOptIn(bool enabled) async =>
      LocalAsrSnapshot(demoOptIn: enabled);
}
