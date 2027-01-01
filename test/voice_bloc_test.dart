import 'dart:async';

import 'package:familiar/features/voice/domain/voice_session.dart';
import 'package:familiar/features/voice/presentation/voice_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _Harness implements VoiceCaptureRepository, VoiceConversationTransport {
  final starts = <VoiceSession>[],
      finishes = <VoiceSession>[],
      cancels = <VoiceSession>[];
  final sends = <VoiceTranscript>[], interrupts = <VoiceSession>[];
  final partials = <VoiceSession, StreamController<VoicePartial>>{};
  final replies = <VoiceSession, StreamController<VoiceReply>>{};
  final pending = <VoiceSession, Completer<VoiceTranscript>>{};
  @override
  Stream<VoicePartial> start(VoiceSession session) {
    starts.add(session);
    return (partials[session] = StreamController<VoicePartial>.broadcast())
        .stream;
  }

  @override
  Future<VoiceTranscript> finish(VoiceSession session) {
    finishes.add(session);
    return (pending[session] = Completer<VoiceTranscript>()).future;
  }

  @override
  Future<void> cancel(VoiceSession session) async {
    cancels.add(session);
  }

  @override
  Stream<VoiceReply> submit(VoiceTranscript transcript) {
    sends.add(transcript);
    return (replies[transcript.session] =
            StreamController<VoiceReply>.broadcast())
        .stream;
  }

  @override
  Future<void> interrupt(VoiceSession session) async {
    interrupts.add(session);
  }

  Future<void> close() async {
    for (final controller in [...partials.values, ...replies.values]) {
      await controller.close();
    }
  }
}

const start = Duration(milliseconds: 100);
const held = Duration(milliseconds: 400);
Future<void> event(VoiceBloc bloc, VoiceEvent event) async {
  bloc.add(event);
  await pumpEventQueue();
}

void main() {
  test('gesture threshold, diagonal cancellation wins, minimum hold exact', () {
    const policy = VoiceGesturePolicy();
    expect(policy.movement(71.9, 0), VoiceGestureDecision.hold);
    expect(policy.movement(72, -72), VoiceGestureDecision.cancel);
    expect(policy.movement(-72, 0), VoiceGestureDecision.cancel);
    expect(policy.movement(0, -72), VoiceGestureDecision.lock);
    expect(policy.movement(20, -71.9), VoiceGestureDecision.hold);
    expect(policy.movement(0, 100), VoiceGestureDecision.cancel);
    expect(policy.movement(double.nan, 0), VoiceGestureDecision.cancel);
    expect(
      policy.mayRelease(start, const Duration(milliseconds: 349)),
      isFalse,
    );
    expect(policy.mayRelease(start, const Duration(milliseconds: 350)), isTrue);
    expect(policy.mayRelease(held, start), isFalse);
  });

  test(
    'default unavailable produces typed error and never records or sends',
    () async {
      final bloc = VoiceBloc(chatId: 'demo-personal');
      addTearDown(bloc.close);
      await event(bloc, const VoiceStartLocked());
      expect(bloc.state.phase, VoicePhase.error);
      expect(bloc.state.failure, VoiceFailureKind.unavailable);
      expect(bloc.state.session, isNull);
    },
  );

  test(
    'short tap, sideways release, pointer loss and foreign pointer cannot send',
    () async {
      final harness = _Harness();
      final bloc = VoiceBloc(
        chatId: 'demo-personal',
        capture: harness,
        transport: harness,
      );
      addTearDown(() async {
        await bloc.close();
        await harness.close();
      });
      await event(bloc, const VoicePressed(7, 100, 100, start));
      await event(bloc, const VoiceReleased(8, held, 100, 100));
      expect(bloc.state.phase, VoicePhase.listening);
      await event(
        bloc,
        const VoiceReleased(7, Duration(milliseconds: 200), 100, 100),
      );
      expect(bloc.state.phase, VoicePhase.idle);
      await event(bloc, const VoicePressed(9, 100, 100, start));
      await event(bloc, const VoiceReleased(9, held, 172, 100));
      expect(bloc.state.phase, VoicePhase.idle);
      await event(bloc, const VoicePressed(11, 100, 100, start));
      await event(bloc, const VoiceMoved(11, 20, 100));
      await event(bloc, const VoiceReleased(11, held, 20, 100));
      expect(bloc.state.phase, VoicePhase.idle);
      await event(bloc, const VoicePressed(12, 100, 100, start));
      await event(bloc, const VoicePointerLost(12));
      expect(bloc.state.phase, VoicePhase.idle);
      expect(harness.finishes, isEmpty);
      expect(harness.sends, isEmpty);
      expect(harness.cancels.length, 4);
    },
  );

  test(
    'hold release sends once; exact partial, transcript, response and final state',
    () async {
      final harness = _Harness();
      final bloc = VoiceBloc(
        chatId: 'demo-library-reading',
        capture: harness,
        transport: harness,
      );
      addTearDown(() async {
        await bloc.close();
        await harness.close();
      });
      await event(bloc, const VoicePressed(7, 100, 100, start));
      final session = bloc.state.session!;
      expect(session.chatId, 'demo-library-reading');
      harness.partials[session]!.add(
        VoicePartial(session, 'Partial demo', isDemo: true),
      );
      await pumpEventQueue();
      expect(bloc.state.partial, 'Partial demo');
      await event(bloc, const VoiceReleased(7, held, 100, 100));
      expect(bloc.state.phase, VoicePhase.transcribing);
      await event(bloc, const VoiceReleased(7, held, 100, 100));
      expect(harness.finishes, [session]);
      harness.pending[session]!.complete(
        VoiceTranscript(session, 'Final demo', isDemo: true),
      );
      await pumpEventQueue();
      expect(bloc.state.phase, VoicePhase.awaitingReply);
      expect(bloc.state.hasPendingReply, isTrue);
      expect(bloc.state.hasTextReply, isFalse);
      expect(harness.sends.single.session, session);
      harness.replies[session]!.add(
        VoiceReply(session, 'Partial reply', isDemo: true, isFinal: false),
      );
      await pumpEventQueue();
      expect(bloc.state.reply, 'Partial reply');
      expect(bloc.state.phase, VoicePhase.awaitingReply);
      expect(bloc.state.hasTextReply, isTrue);
      harness.replies[session]!.add(
        VoiceReply(session, 'Final reply', isDemo: true, isFinal: true),
      );
      await pumpEventQueue();
      expect(bloc.state.phase, VoicePhase.idle);
      expect(bloc.state.transcript, 'Final demo');
      expect(bloc.state.reply, 'Final reply');
      expect(bloc.state.hasPendingReply, isFalse);
      expect(bloc.state.hasTextReply, isFalse);
      expect(bloc.state.session, isNull);
    },
  );

  test(
    'swipe up locks; release does not send; explicit stop sends exactly once',
    () async {
      final harness = _Harness();
      final bloc = VoiceBloc(
        chatId: 'demo-personal',
        capture: harness,
        transport: harness,
      );
      addTearDown(() async {
        await bloc.close();
        await harness.close();
      });
      await event(bloc, const VoicePressed(1, 100, 100, start));
      await event(bloc, const VoiceMoved(1, 100, 28));
      expect(bloc.state.phase, VoicePhase.locked);
      await event(bloc, const VoiceReleased(1, held, 100, 28));
      expect(bloc.state.phase, VoicePhase.locked);
      expect(harness.finishes, isEmpty);
      final session = bloc.state.session!;
      await event(bloc, const VoiceStopAndSend());
      await event(bloc, const VoiceStopAndSend());
      expect(harness.finishes, [session]);
      harness.pending[session]!.complete(
        VoiceTranscript(session, 'Demo text', isDemo: true),
      );
      await pumpEventQueue();
      expect(harness.sends.length, 1);
      await event(bloc, const VoiceInterrupt());
      expect(bloc.state.phase, VoicePhase.interrupted);
      harness.replies[session]!.add(
        VoiceReply(session, 'STALE', isDemo: true, isFinal: true),
      );
      await pumpEventQueue();
      expect(bloc.state.reply, isNot('STALE'));
      expect(harness.interrupts, contains(session));
    },
  );

  test(
    'vertical release locks, locked pointer cancel aborts, hands-free explicit cancel',
    () async {
      final harness = _Harness();
      final bloc = VoiceBloc(
        chatId: 'demo-personal',
        capture: harness,
        transport: harness,
      );
      addTearDown(() async {
        await bloc.close();
        await harness.close();
      });
      await event(bloc, const VoicePressed(1, 100, 100, start));
      await event(bloc, const VoiceReleased(1, held, 100, 20));
      expect(bloc.state.phase, VoicePhase.locked);
      expect(harness.finishes, isEmpty);
      await event(bloc, const VoiceAbort());
      await event(bloc, const VoicePressed(2, 100, 100, start));
      await event(bloc, const VoiceMoved(2, 100, 20));
      await event(bloc, const VoicePointerLost(2));
      expect(bloc.state.phase, VoicePhase.idle);
      await event(bloc, const VoiceStartLocked());
      expect(bloc.state.phase, VoicePhase.locked);
      await event(bloc, const VoiceAbort());
      expect(bloc.state.phase, VoicePhase.idle);
      expect(harness.finishes, isEmpty);
    },
  );

  test(
    'abort while transcribing drops stale completion and a new session is independent',
    () async {
      final harness = _Harness();
      final bloc = VoiceBloc(
        chatId: 'demo-library-reading',
        capture: harness,
        transport: harness,
      );
      addTearDown(() async {
        await bloc.close();
        await harness.close();
      });
      await event(bloc, const VoiceStartLocked());
      final old = bloc.state.session!;
      await event(bloc, const VoiceStopAndSend());
      await event(bloc, const VoiceAbort());
      await event(bloc, const VoiceStartLocked());
      final next = bloc.state.session!;
      expect(next, isNot(old));
      harness.pending[old]!.complete(
        VoiceTranscript(old, 'Stale content', isDemo: true),
      );
      await pumpEventQueue();
      expect(bloc.state.phase, VoicePhase.locked);
      expect(bloc.state.session, next);
      expect(bloc.state.transcript, isEmpty);
      expect(harness.sends, isEmpty);
    },
  );

  test('interrupt invalidates old text events before a new demo reply', () async {
    final harness = _Harness();
    final bloc = VoiceBloc(
      chatId: 'demo-personal',
      capture: harness,
      transport: harness,
    );
    addTearDown(() async {
      await bloc.close();
      await harness.close();
    });
    await event(bloc, const VoiceStartLocked());
    final old = bloc.state.session!;
    await event(bloc, const VoiceStopAndSend());
    harness.pending[old]!.complete(
      VoiceTranscript(old, 'First transcript', isDemo: true),
    );
    await pumpEventQueue();
    expect(bloc.state.hasPendingReply, isTrue);
    expect(bloc.state.hasTextReply, isFalse);
    await event(bloc, const VoiceInterrupt());
    expect(bloc.state.phase, VoicePhase.interrupted);
    expect(bloc.state.hasPendingReply, isFalse);
    await event(bloc, const VoiceStartLocked());
    final next = bloc.state.session!;
    await event(bloc, const VoiceStopAndSend());
    harness.pending[next]!.complete(
      VoiceTranscript(next, 'Next transcript', isDemo: true),
    );
    await pumpEventQueue();
    harness.replies[old]!.add(
      VoiceReply(old, 'STALE', isDemo: true, isFinal: true),
    );
    await pumpEventQueue();
    expect(bloc.state.session, next);
    expect(bloc.state.hasPendingReply, isTrue);
    expect(bloc.state.hasTextReply, isFalse);
    expect(bloc.state.reply, isEmpty);
    harness.replies[next]!.add(
      VoiceReply(next, 'Next text', isDemo: true, isFinal: false),
    );
    await pumpEventQueue();
    expect(bloc.state.hasTextReply, isTrue);
    expect(bloc.state.reply, 'Next text');
    await event(bloc, const VoiceAbort());
    expect(bloc.state.phase, VoicePhase.idle);
    expect(bloc.state.hasTextReply, isFalse);
  });

  test(
    'foreign partial/transcript and non-demo payload are rejected before submit',
    () async {
      final harness = _Harness();
      final bloc = VoiceBloc(
        chatId: 'demo-personal',
        capture: harness,
        transport: harness,
      );
      addTearDown(() async {
        await bloc.close();
        await harness.close();
      });
      await event(bloc, const VoiceStartLocked());
      final current = bloc.state.session!;
      const foreign = VoiceSession(chatId: 'other', id: 'foreign');
      harness.partials[current]!.add(
        const VoicePartial(foreign, 'Wrong scope', isDemo: true),
      );
      await pumpEventQueue();
      expect(bloc.state.phase, VoicePhase.error);
      expect(bloc.state.failure, VoiceFailureKind.protocol);
      await event(bloc, const VoiceStartLocked());
      final next = bloc.state.session!;
      await event(bloc, const VoiceStopAndSend());
      harness.pending[next]!.complete(
        VoiceTranscript(next, 'Non-demo', isDemo: false),
      );
      await pumpEventQueue();
      expect(bloc.state.phase, VoicePhase.error);
      expect(harness.sends, isEmpty);
    },
  );

  test(
    'close before delayed finish and wrong reply cannot expose other chat',
    () async {
      final harness = _Harness();
      final bloc = VoiceBloc(
        chatId: 'demo-personal',
        capture: harness,
        transport: harness,
      );
      await event(bloc, const VoiceStartLocked());
      final current = bloc.state.session!;
      await event(bloc, const VoiceStopAndSend());
      harness.pending[current]!.complete(
        VoiceTranscript(current, 'Demo', isDemo: true),
      );
      await pumpEventQueue();
      harness.replies[current]!.add(
        const VoiceReply(
          VoiceSession(chatId: 'other', id: 'other'),
          'Foreign reply',
          isDemo: true,
          isFinal: true,
        ),
      );
      await pumpEventQueue();
      expect(bloc.state.phase, VoicePhase.error);
      expect(bloc.state.reply, isEmpty);
      await event(bloc, const VoiceStartLocked());
      final next = bloc.state.session!;
      await event(bloc, const VoiceStopAndSend());
      await bloc.close();
      harness.pending[next]!.complete(
        VoiceTranscript(next, 'Closed stale', isDemo: true),
      );
      await pumpEventQueue();
      expect(harness.sends.length, 1);
      expect(harness.cancels, contains(next));
      await harness.close();
    },
  );
}
