import 'dart:async';

import '../domain/voice_session.dart';

/// Simulates only state transitions and fixed text. No microphone, recording,
/// media playback, real conversations or network calls. One adapter per chat.
class DemoVoiceAdapter
    implements VoiceCaptureRepository, VoiceConversationTransport {
  DemoVoiceAdapter({required this.chatId, required this.russian});
  final String chatId;
  final bool russian;
  VoiceSession? _capturing, _finished, _speaking;
  StreamController<VoicePartial>? _partialController;
  StreamController<VoiceReply>? _replyController;
  final _partialTimers = <Timer>[];
  Timer? _finishTimer, _replyTimer;
  Completer<VoiceTranscript>? _finishResult;

  String get _partial =>
      russian ? 'Пример голосового текста…' : 'Sample voice text…';
  String get _final => russian
      ? 'Демонстрационный голосовой текст.'
      : 'Synthetic voice transcript.';
  String get _reply => russian
      ? 'Демо-ответ: голосовой сценарий завершён.'
      : 'Demo reply: voice flow completed.';

  @override
  Stream<VoicePartial> start(VoiceSession session) {
    if (session.chatId != chatId ||
        _capturing != null ||
        _finished != null ||
        _speaking != null) {
      throw const VoiceFailure(VoiceFailureKind.capture);
    }
    _capturing = session;
    final controller = StreamController<VoicePartial>();
    _partialController = controller;
    controller.onListen = () {
      _partialTimers.add(
        Timer(const Duration(milliseconds: 120), () {
          if (_capturing == session && !controller.isClosed) {
            controller.add(VoicePartial(session, _partial, isDemo: true));
          }
        }),
      );
      _partialTimers.add(
        Timer(const Duration(milliseconds: 420), () {
          if (_capturing == session && !controller.isClosed) {
            controller.add(VoicePartial(session, _final, isDemo: true));
          }
        }),
      );
    };
    controller.onCancel = () {
      if (_partialController == controller) _stopPartials();
    };
    return controller.stream;
  }

  void _stopPartials() {
    for (final timer in _partialTimers) {
      timer.cancel();
    }
    _partialTimers.clear();
    final controller = _partialController;
    _partialController = null;
    if (controller != null && !controller.isClosed) {
      unawaited(controller.close());
    }
  }

  @override
  Future<VoiceTranscript> finish(VoiceSession session) {
    if (_capturing != session) {
      throw const VoiceFailure(VoiceFailureKind.capture);
    }
    _capturing = null;
    _stopPartials();
    _finished = session;
    final result = Completer<VoiceTranscript>();
    _finishResult = result;
    _finishTimer = Timer(const Duration(milliseconds: 180), () {
      _finishTimer = null;
      _finishResult = null;
      if (_finished == session && !result.isCompleted) {
        result.complete(VoiceTranscript(session, _final, isDemo: true));
      }
    });
    return result.future;
  }

  @override
  Future<void> cancel(VoiceSession session) async {
    if (_capturing == session) {
      _capturing = null;
      _stopPartials();
    }
    if (_finished == session) {
      _finished = null;
      _finishTimer?.cancel();
      _finishTimer = null;
      final result = _finishResult;
      _finishResult = null;
      if (result != null && !result.isCompleted) {
        result.completeError(const VoiceFailure(VoiceFailureKind.capture));
      }
    }
  }

  @override
  Stream<VoiceReply> submit(VoiceTranscript transcript) {
    if (!transcript.isDemo ||
        transcript.session.chatId != chatId ||
        _finished != transcript.session ||
        _speaking != null ||
        transcript.text != _final) {
      throw const VoiceFailure(VoiceFailureKind.transport);
    }
    final session = transcript.session;
    _finished = null;
    _speaking = session;
    final controller = StreamController<VoiceReply>();
    _replyController = controller;
    controller.onListen = () {
      controller.add(
        VoiceReply(
          session,
          russian ? 'Демо-ответ…' : 'Demo reply…',
          isDemo: true,
          isFinal: false,
        ),
      );
      _replyTimer = Timer(const Duration(milliseconds: 600), () {
        if (_speaking == session && !controller.isClosed) {
          controller.add(
            VoiceReply(session, _reply, isDemo: true, isFinal: true),
          );
          _stopReply();
        }
      });
    };
    controller.onCancel = () {
      if (_replyController == controller) _stopReply();
    };
    return controller.stream;
  }

  void _stopReply() {
    _speaking = null;
    _replyTimer?.cancel();
    _replyTimer = null;
    final controller = _replyController;
    _replyController = null;
    if (controller != null && !controller.isClosed) {
      unawaited(controller.close());
    }
  }

  @override
  Future<void> interrupt(VoiceSession session) async {
    if (_speaking == session) _stopReply();
    if (_finished == session) await cancel(session);
  }
}
