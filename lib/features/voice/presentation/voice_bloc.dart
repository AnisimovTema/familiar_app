import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../chat/domain/chat_client_id.dart';
import '../domain/voice_session.dart';

enum VoicePhase {
  idle,
  listening,
  locked,
  transcribing,
  awaitingReply,
  interrupted,
  error,
}

class VoiceState {
  const VoiceState({
    this.phase = VoicePhase.idle,
    this.session,
    this.partial = '',
    this.transcript = '',
    this.reply = '',
    this.failure,
  });
  final VoicePhase phase;
  final VoiceSession? session;
  final String partial, transcript, reply;
  final VoiceFailureKind? failure;
  bool get canStart =>
      phase == VoicePhase.idle ||
      phase == VoicePhase.error ||
      phase == VoicePhase.interrupted;
  /// This demo has no actual audio sink. Text progress is never speaking.
  bool get hasPendingReply => phase == VoicePhase.awaitingReply;
  bool get hasTextReply => hasPendingReply && reply.trim().isNotEmpty;
  bool get hasActiveCapture =>
      phase == VoicePhase.listening || phase == VoicePhase.locked;
  VoiceState copyWith({
    VoicePhase? phase,
    String? partial,
    String? transcript,
    String? reply,
  }) => VoiceState(
    phase: phase ?? this.phase,
    session: session,
    partial: partial ?? this.partial,
    transcript: transcript ?? this.transcript,
    reply: reply ?? this.reply,
    failure: failure,
  );
}

sealed class VoiceEvent {
  const VoiceEvent();
}

class VoicePressed extends VoiceEvent {
  const VoicePressed(this.pointer, this.x, this.y, this.timestamp);
  final int pointer;
  final double x, y;
  final Duration timestamp;
}

class VoiceMoved extends VoiceEvent {
  const VoiceMoved(this.pointer, this.x, this.y);
  final int pointer;
  final double x, y;
}

class VoiceReleased extends VoiceEvent {
  const VoiceReleased(this.pointer, this.timestamp, this.x, this.y);
  final int pointer;
  final Duration timestamp;
  final double x, y;
}

class VoicePointerLost extends VoiceEvent {
  const VoicePointerLost(this.pointer);
  final int pointer;
}

class VoiceStartLocked extends VoiceEvent {
  const VoiceStartLocked();
}

class VoiceStopAndSend extends VoiceEvent {
  const VoiceStopAndSend();
}

class VoiceAbort extends VoiceEvent {
  const VoiceAbort();
}

class VoiceInterrupt extends VoiceEvent {
  const VoiceInterrupt();
}

class _Partial extends VoiceEvent {
  const _Partial(this.session, this.frame);
  final VoiceSession session;
  final VoicePartial frame;
}

class _Transcript extends VoiceEvent {
  const _Transcript(this.session, this.transcript);
  final VoiceSession session;
  final VoiceTranscript transcript;
}

class _Reply extends VoiceEvent {
  const _Reply(this.session, this.frame);
  final VoiceSession session;
  final VoiceReply frame;
}

class _Failed extends VoiceEvent {
  const _Failed(this.session, this.kind);
  final VoiceSession session;
  final VoiceFailureKind kind;
}

class _ReplyEnded extends VoiceEvent {
  const _ReplyEnded(this.session);
  final VoiceSession session;
}

/// Each chat view owns one controller. All transport updates carry exact
/// session scope, and stale/cancelled events cannot start a send.
class VoiceBloc extends Bloc<VoiceEvent, VoiceState> {
  VoiceBloc({
    required this.chatId,
    this._capture = const UnavailableVoiceCapture(),
    this._transport = const UnavailableVoiceTransport(),
    this._gestures = const VoiceGesturePolicy(),
  }) : super(const VoiceState()) {
    on<VoicePressed>((e, emit) {
      if (_closing ||
          !state.canStart ||
          _pointer != null ||
          !e.x.isFinite ||
          !e.y.isFinite) {
        return;
      }
      _pointer = e.pointer;
      _x = e.x;
      _y = e.y;
      _pressedAt = e.timestamp;
      _start(emit, locked: false);
    });
    on<VoiceMoved>((e, emit) {
      if (state.phase != VoicePhase.listening || _pointer != e.pointer) return;
      switch (_gestures.movement(e.x - _x, e.y - _y)) {
        case VoiceGestureDecision.hold:
          break;
        case VoiceGestureDecision.lock:
          emit(state.copyWith(phase: VoicePhase.locked));
        case VoiceGestureDecision.cancel:
          _abort(emit);
      }
    });
    on<VoiceReleased>((e, emit) {
      if (_pointer != e.pointer) return;
      _pointer = null;
      if (state.phase == VoicePhase.locked) {
        return; // locked release is NEVER a send
      }
      if (state.phase != VoicePhase.listening) return;
      switch (_gestures.movement(e.x - _x, e.y - _y)) {
        case VoiceGestureDecision.cancel:
          _abort(emit);
          return;
        case VoiceGestureDecision.lock:
          emit(state.copyWith(phase: VoicePhase.locked));
          return;
        case VoiceGestureDecision.hold:
          break;
      }
      if (!_gestures.mayRelease(_pressedAt, e.timestamp)) {
        _abort(emit);
        return;
      }
      _finish(emit);
    });
    on<VoicePointerLost>((e, emit) {
      if (_pointer == e.pointer) _abort(emit);
    });
    on<VoiceStartLocked>((e, emit) {
      if (state.canStart && _pointer == null) _start(emit, locked: true);
    });
    on<VoiceStopAndSend>((e, emit) {
      if (state.phase == VoicePhase.locked) _finish(emit);
    });
    on<VoiceAbort>((e, emit) => _abort(emit));
    on<VoiceInterrupt>((e, emit) {
      if (!state.hasPendingReply) return;
      final previous = state;
      _invalidate();
      emit(
        VoiceState(
          phase: VoicePhase.interrupted,
          transcript: previous.transcript,
          reply: previous.reply,
        ),
      );
    });
    on<_Partial>((e, emit) {
      if (!_current(e.session) || !state.hasActiveCapture) return;
      if (e.frame.session != e.session ||
          !e.frame.isDemo ||
          e.frame.text.length > 3000) {
        _fail(VoiceFailureKind.protocol, emit);
        return;
      }
      emit(state.copyWith(partial: e.frame.text));
    });
    on<_Transcript>((e, emit) {
      if (!_current(e.session) || state.phase != VoicePhase.transcribing) {
        return;
      }
      if (e.transcript.session != e.session ||
          !e.transcript.isDemo ||
          e.transcript.text.trim().isEmpty ||
          e.transcript.text.length > 3000) {
        _fail(VoiceFailureKind.protocol, emit);
        return;
      }
      emit(
        state.copyWith(
          phase: VoicePhase.awaitingReply,
          transcript: e.transcript.text,
          partial: '',
        ),
      );
      try {
        _reply = _transport
            .submit(e.transcript)
            .listen(
              (frame) => _enqueue(_Reply(e.session, frame)),
              onError: (Object error, StackTrace _) => _enqueue(
                _Failed(e.session, _kind(error, VoiceFailureKind.transport)),
              ),
              onDone: () => _enqueue(_ReplyEnded(e.session)),
            );
      } catch (error) {
        _fail(_kind(error, VoiceFailureKind.transport), emit);
      }
    });
    on<_Reply>((e, emit) {
      if (!_current(e.session) || !state.hasPendingReply) {
        return;
      }
      if (e.frame.session != e.session ||
          !e.frame.isDemo ||
          e.frame.text.length > 3000) {
        _fail(VoiceFailureKind.protocol, emit);
        return;
      }
      if (e.frame.isFinal) {
        if (e.frame.text.trim().isEmpty) {
          _fail(VoiceFailureKind.protocol, emit);
          return;
        }
        final transcript = state.transcript;
        _invalidate(notifyTransport: false);
        emit(VoiceState(transcript: transcript, reply: e.frame.text));
      } else {
        emit(state.copyWith(reply: e.frame.text));
      }
    });
    on<_ReplyEnded>((e, emit) {
      if (_current(e.session) && state.hasPendingReply) {
        _fail(VoiceFailureKind.protocol, emit);
      }
    });
    on<_Failed>((e, emit) {
      if (_current(e.session)) _fail(e.kind, emit);
    });
  }

  final String chatId;
  final VoiceCaptureRepository _capture;
  final VoiceConversationTransport _transport;
  final VoiceGesturePolicy _gestures;
  VoiceSession? _session;
  StreamSubscription<VoicePartial>? _partials;
  StreamSubscription<VoiceReply>? _reply;
  int? _pointer;
  double _x = 0, _y = 0;
  Duration _pressedAt = Duration.zero;
  bool _closing = false;

  bool _current(VoiceSession session) =>
      !_closing && _session == session && session.chatId == chatId;
  void _enqueue(VoiceEvent event) {
    if (!_closing && !isClosed) add(event);
  }

  static VoiceFailureKind _kind(Object error, VoiceFailureKind fallback) =>
      error is VoiceFailure ? error.kind : fallback;

  void _start(Emitter<VoiceState> emit, {required bool locked}) {
    if (_closing) return;
    final session = VoiceSession(chatId: chatId, id: newChatClientId());
    _session = session;
    emit(
      VoiceState(
        phase: locked ? VoicePhase.locked : VoicePhase.listening,
        session: session,
      ),
    );
    try {
      _partials = _capture
          .start(session)
          .listen(
            (frame) => _enqueue(_Partial(session, frame)),
            onError: (Object error, StackTrace _) => _enqueue(
              _Failed(session, _kind(error, VoiceFailureKind.capture)),
            ),
          );
    } catch (error) {
      _fail(_kind(error, VoiceFailureKind.capture), emit);
    }
  }

  void _finish(Emitter<VoiceState> emit) {
    final session = _session;
    if (_closing || session == null || !state.hasActiveCapture) return;
    _pointer = null;
    final partials = _partials;
    _partials = null;
    if (partials != null) unawaited(_ignore(partials.cancel));
    emit(state.copyWith(phase: VoicePhase.transcribing));
    unawaited(_finishCapture(session));
  }

  Future<void> _finishCapture(VoiceSession session) async {
    try {
      final transcript = await _capture.finish(session);
      _enqueue(_Transcript(session, transcript));
    } catch (error) {
      _enqueue(_Failed(session, _kind(error, VoiceFailureKind.capture)));
    }
  }

  void _abort(Emitter<VoiceState> emit) {
    _invalidate();
    emit(const VoiceState());
  }

  void _fail(VoiceFailureKind kind, Emitter<VoiceState> emit) {
    _invalidate();
    emit(VoiceState(phase: VoicePhase.error, failure: kind));
  }

  Future<void> _ignore(Future<void> Function() cleanup) async {
    try {
      await cleanup();
    } catch (_) {
      /* authority already invalidated */
    }
  }

  void _invalidate({bool notifyTransport = true}) {
    final old = _session, partials = _partials, reply = _reply;
    _session = null;
    _pointer = null;
    _partials = null;
    _reply = null;
    if (old != null && notifyTransport) {
      unawaited(_ignore(() => _capture.cancel(old)));
      unawaited(_ignore(() => _transport.interrupt(old)));
    }
    if (partials != null) unawaited(_ignore(partials.cancel));
    if (reply != null) unawaited(_ignore(reply.cancel));
  }

  @override
  Future<void> close() async {
    _closing = true;
    _invalidate();
    await super.close();
  }
}
