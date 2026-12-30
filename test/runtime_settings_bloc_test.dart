import 'dart:async';

import 'package:familiar/features/runtime_settings/data/demo_runtime_settings_repository.dart';
import 'package:familiar/features/runtime_settings/domain/runtime_settings.dart';
import 'package:familiar/features/runtime_settings/presentation/runtime_settings_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class DeferredModes implements RuntimeModeRepository {
  final switches = <Completer<RuntimeModeSnapshot>>[];
  final idleRequests = <Completer<RuntimeModeSnapshot>>[];
  final recoveryRequests = <Completer<RuntimeModeSnapshot>>[];

  @override
  Future<RuntimeModeSnapshot> switchMode(
    RuntimeModeSnapshot current,
    RuntimeMode target,
  ) {
    final next = Completer<RuntimeModeSnapshot>();
    switches.add(next);
    return next.future;
  }

  @override
  Future<RuntimeModeSnapshot> recoverAssistant(RuntimeModeSnapshot current) {
    final next = Completer<RuntimeModeSnapshot>();
    recoveryRequests.add(next);
    return next.future;
  }

  @override
  Future<RuntimeModeSnapshot> setIdleReturn(
    RuntimeModeSnapshot current,
    IdleReturnDelay target,
  ) {
    final next = Completer<RuntimeModeSnapshot>();
    idleRequests.add(next);
    return next.future;
  }
}

class ErroneousAsr implements LocalAsrSettingsRepository {
  @override
  Future<LocalAsrSnapshot> setDemoOptIn(bool enabled) async => LocalAsrSnapshot(
    demoOptIn: enabled,
    availability: LocalAsrAvailability.ready,
    permission: LocalAsrPermission.granted,
  );
}

void main() {
  test(
    'explicit mode switch waits for typed preview result, no duplicate call',
    () async {
      final modes = DeferredModes();
      final bloc = RuntimeSettingsBloc(
        modes,
        const DemoLocalAsrSettingsRepository(),
      );
      addTearDown(bloc.close);
      await bloc.switchMode(RuntimeMode.maximum);
      expect(modes.switches, isEmpty);
      bloc.openView();
      final pending = bloc.switchMode(RuntimeMode.maximum);
      expect(bloc.state.runtime.mode, RuntimeMode.assistant);
      expect(bloc.state.targetMode, RuntimeMode.maximum);
      expect(bloc.state.callBlock, RuntimeCallBlock.switchingModel);
      expect(bloc.state.runtime.checkpoint, RuntimeCheckpoint.demoActiveJob);
      await bloc.switchMode(RuntimeMode.maximum);
      await bloc.setIdleReturn(IdleReturnDelay.fiveMinutes);
      expect(modes.switches, hasLength(1));
      expect(modes.idleRequests, isEmpty);
      modes.switches.single.complete(
        const RuntimeModeSnapshot(
          mode: RuntimeMode.maximum,
          checkpoint: RuntimeCheckpoint.demoSaved,
        ),
      );
      await pending;
      expect(bloc.state.busy, isFalse);
      expect(bloc.state.runtime.mode, RuntimeMode.maximum);
      expect(bloc.state.callBlock, RuntimeCallBlock.maximumPreview);
      expect(bloc.state.runtime.checkpoint, RuntimeCheckpoint.demoSaved);
    },
  );

  test(
    'invalid and failed replies never replace confirmed mode or idle setting',
    () async {
      final modes = DeferredModes();
      final bloc = RuntimeSettingsBloc(
        modes,
        const DemoLocalAsrSettingsRepository(),
      )..openView();
      addTearDown(bloc.close);
      final first = bloc.switchMode(RuntimeMode.maximum);
      modes.switches.single.complete(
        const RuntimeModeSnapshot(mode: RuntimeMode.maximum),
      );
      await first;
      expect(bloc.state.failure, RuntimeSettingsFailure.unexpectedReply);
      expect(bloc.state.runtime.mode, RuntimeMode.assistant);
      final retry = bloc.switchMode(RuntimeMode.maximum);
      modes.switches.last.completeError(
        const RuntimeSettingsException(RuntimeSettingsFailure.unavailable),
      );
      await retry;
      expect(bloc.state.failure, RuntimeSettingsFailure.unavailable);
      expect(bloc.state.runtime.mode, RuntimeMode.assistant);
      final idle = bloc.setIdleReturn(IdleReturnDelay.fiveMinutes);
      modes.idleRequests.single.complete(
        const RuntimeModeSnapshot(
          mode: RuntimeMode.maximum,
          idleReturn: IdleReturnDelay.fiveMinutes,
        ),
      );
      await idle;
      expect(bloc.state.failure, RuntimeSettingsFailure.unexpectedReply);
      expect(bloc.state.runtime.idleReturn, IdleReturnDelay.tenMinutes);
      expect(bloc.state.runtime.mode, RuntimeMode.assistant);
    },
  );

  test(
    'view close fences pending preview and late replies after reopening',
    () async {
      final modes = DeferredModes();
      final bloc = RuntimeSettingsBloc(
        modes,
        const DemoLocalAsrSettingsRepository(),
      )..openView();
      addTearDown(bloc.close);
      final old = bloc.switchMode(RuntimeMode.maximum);
      bloc.closeView();
      expect(bloc.state.busy, false);
      await bloc.switchMode(RuntimeMode.maximum);
      expect(modes.switches, hasLength(1));
      bloc.openView();
      final fresh = bloc.setIdleReturn(IdleReturnDelay.fiveMinutes);
      modes.idleRequests.single.complete(
        const RuntimeModeSnapshot(idleReturn: IdleReturnDelay.fiveMinutes),
      );
      await fresh;
      modes.switches.single.complete(
        const RuntimeModeSnapshot(
          mode: RuntimeMode.maximum,
          checkpoint: RuntimeCheckpoint.demoSaved,
        ),
      );
      await old;
      expect(bloc.state.runtime.mode, RuntimeMode.assistant);
      expect(bloc.state.runtime.idleReturn, IdleReturnDelay.fiveMinutes);
    },
  );

  test(
    'idle preference and ASR opt-in are independent and cannot enable mic',
    () async {
      final bloc = RuntimeSettingsBloc(
        const DemoRuntimeModeRepository(delay: Duration.zero),
        const DemoLocalAsrSettingsRepository(),
      )..openView();
      addTearDown(bloc.close);
      await bloc.switchMode(RuntimeMode.maximum);
      await bloc.setIdleReturn(IdleReturnDelay.disabled);
      await bloc.setLocalAsrOptIn(true);
      expect(bloc.state.runtime.mode, RuntimeMode.maximum);
      expect(bloc.state.runtime.idleReturn, IdleReturnDelay.disabled);
      expect(bloc.state.localAsr.demoOptIn, true);
      expect(bloc.state.localAsr.availability, LocalAsrAvailability.notBundled);
      expect(bloc.state.localAsr.permission, LocalAsrPermission.notRequested);
      await bloc.switchMode(RuntimeMode.assistant);
      expect(bloc.state.callBlock, RuntimeCallBlock.disconnected);
      expect(bloc.state.localAsr.demoOptIn, true);
      await bloc.setLocalAsrOptIn(false);
      expect(bloc.state.localAsr.demoOptIn, false);
    },
  );

  test(
    'unexpected permission or loaded-model claims fail closed in preview',
    () async {
      final bloc = RuntimeSettingsBloc(
        const DemoRuntimeModeRepository(),
        ErroneousAsr(),
      )..openView();
      addTearDown(bloc.close);
      await bloc.setLocalAsrOptIn(true);
      expect(bloc.state.failure, RuntimeSettingsFailure.unexpectedReply);
      expect(bloc.state.localAsr.demoOptIn, false);
      expect(bloc.state.localAsr.availability, LocalAsrAvailability.notBundled);
      expect(bloc.state.localAsr.permission, LocalAsrPermission.notRequested);
    },
  );

  test('disposed bloc ignores late result after app session ends', () async {
    final modes = DeferredModes();
    final bloc = RuntimeSettingsBloc(
      modes,
      const DemoLocalAsrSettingsRepository(),
    )..openView();
    final pending = bloc.switchMode(RuntimeMode.maximum);
    await bloc.close();
    modes.switches.single.complete(
      const RuntimeModeSnapshot(
        mode: RuntimeMode.maximum,
        checkpoint: RuntimeCheckpoint.demoSaved,
      ),
    );
    await pending;
    expect(bloc.isClosed, true);
  });
  test('reported failed Maximum load explicitly restores Assistant without losing local checkpoint', () async {
    final modes = DeferredModes();
    final bloc = RuntimeSettingsBloc(
      modes,
      const DemoLocalAsrSettingsRepository(),
    )..openView();
    addTearDown(bloc.close);
    await bloc.setLocalAsrOptIn(true);
    final pending = bloc.switchMode(RuntimeMode.maximum);
    modes.switches.single.completeError(
      const RuntimeSettingsException(
        RuntimeSettingsFailure.loadFailedAssistantRestored,
      ),
    );
    await pending;
    expect(bloc.state.runtime.mode, RuntimeMode.assistant);
    expect(bloc.state.recovery, RuntimeRecovery.assistantRestored);
    expect(
      bloc.state.failure,
      RuntimeSettingsFailure.loadFailedAssistantRestored,
    );
    expect(bloc.state.callBlock, RuntimeCallBlock.disconnected);
    expect(bloc.state.runtime.checkpoint, RuntimeCheckpoint.demoActiveJob);
    expect(bloc.state.localAsr.demoOptIn, true);
  });

  test('blocked load recovery is not inferred; explicit retry must return Assistant', () async {
    final modes = DeferredModes();
    final bloc = RuntimeSettingsBloc(
      modes,
      const DemoLocalAsrSettingsRepository(),
    )..openView();
    addTearDown(bloc.close);
    final pending = bloc.switchMode(RuntimeMode.maximum);
    modes.switches.single.completeError(
      const RuntimeSettingsException(
        RuntimeSettingsFailure.loadFailedRecoveryBlocked,
      ),
    );
    await pending;
    expect(bloc.state.runtime.mode, RuntimeMode.assistant);
    expect(bloc.state.recovery, RuntimeRecovery.blocked);
    expect(bloc.state.callBlock, RuntimeCallBlock.recoveryBlocked);
    expect(bloc.state.canEdit, false);
    await bloc.switchMode(RuntimeMode.maximum);
    await bloc.setIdleReturn(IdleReturnDelay.fiveMinutes);
    await bloc.setLocalAsrOptIn(true);
    expect(modes.switches, hasLength(1));
    expect(modes.idleRequests, isEmpty);
    expect(bloc.state.localAsr.demoOptIn, false);
    final before = bloc.state.runtime;
    bloc.closeView();
    bloc.openView();
    expect(bloc.state.recovery, RuntimeRecovery.blocked);
    final invalid = bloc.recoverAssistant();
    expect(bloc.state.targetMode, RuntimeMode.assistant);
    modes.recoveryRequests.single.complete(
      before.copyWith(mode: RuntimeMode.maximum),
    );
    await invalid;
    expect(bloc.state.recovery, RuntimeRecovery.blocked);
    expect(bloc.state.failure, RuntimeSettingsFailure.unexpectedReply);
    final retry = bloc.recoverAssistant();
    modes.recoveryRequests.last.complete(
      before.copyWith(mode: RuntimeMode.assistant),
    );
    await retry;
    expect(bloc.state.recovery, RuntimeRecovery.assistantRestored);
    expect(bloc.state.runtime.mode, RuntimeMode.assistant);
    expect(bloc.state.canEdit, true);
    expect(bloc.state.runtime.checkpoint, before.checkpoint);
    expect(bloc.state.runtime.idleReturn, before.idleReturn);
  });
}
