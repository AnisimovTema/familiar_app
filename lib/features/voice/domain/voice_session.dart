/// No audio bytes, microphone permission, or Core credentials cross this seam.
/// This is a local voice UX exercise, not actual recording or speech playback.
class VoiceSession {
  const VoiceSession({required this.chatId, required this.id});
  final String chatId, id;
  @override
  bool operator ==(Object other) =>
      other is VoiceSession && other.chatId == chatId && other.id == id;
  @override
  int get hashCode => Object.hash(chatId, id);
}

enum VoiceFailureKind { unavailable, capture, transport, protocol }

class VoiceFailure implements Exception {
  const VoiceFailure(this.kind);
  final VoiceFailureKind kind;
  @override
  String toString() => 'VoiceFailure(${kind.name})';
}

class VoicePartial {
  const VoicePartial(this.session, this.text, {required this.isDemo});
  final VoiceSession session;
  final String text;
  final bool isDemo;
}

class VoiceTranscript {
  const VoiceTranscript(this.session, this.text, {required this.isDemo});
  final VoiceSession session;
  final String text;
  final bool isDemo;
}

class VoiceReply {
  const VoiceReply(
    this.session,
    this.text, {
    required this.isDemo,
    required this.isFinal,
  });
  final VoiceSession session;
  final String text;
  final bool isDemo, isFinal;
}

abstract interface class VoiceCaptureRepository {
  Stream<VoicePartial> start(VoiceSession session);
  Future<VoiceTranscript> finish(VoiceSession session);
  Future<void> cancel(VoiceSession session);
}

abstract interface class VoiceConversationTransport {
  Stream<VoiceReply> submit(VoiceTranscript transcript);
  Future<void> interrupt(VoiceSession session);
}

/// Default fail-closed. Never request native microphone permission or audio.
class UnavailableVoiceCapture implements VoiceCaptureRepository {
  const UnavailableVoiceCapture();
  @override
  Stream<VoicePartial> start(VoiceSession session) async* {
    throw const VoiceFailure(VoiceFailureKind.unavailable);
  }

  @override
  Future<VoiceTranscript> finish(VoiceSession session) async =>
      throw const VoiceFailure(VoiceFailureKind.unavailable);
  @override
  Future<void> cancel(VoiceSession session) async {}
}

class UnavailableVoiceTransport implements VoiceConversationTransport {
  const UnavailableVoiceTransport();
  @override
  Stream<VoiceReply> submit(VoiceTranscript transcript) async* {
    throw const VoiceFailure(VoiceFailureKind.unavailable);
  }

  @override
  Future<void> interrupt(VoiceSession session) async {}
}

enum VoiceGestureDecision { hold, lock, cancel }

/// Global pointer displacement in logical pixels; horizontal wins ties so a
/// diagonal cancellation is never accidentally treated as a lock gesture.
class VoiceGesturePolicy {
  const VoiceGesturePolicy();
  static const threshold = 72.0;
  static const minimumHold = Duration(milliseconds: 250);
  VoiceGestureDecision movement(double dx, double dy) {
    if (!dx.isFinite || !dy.isFinite) return VoiceGestureDecision.cancel;
    if (dx.abs() >= threshold && dx.abs() >= dy.abs()) {
      return VoiceGestureDecision.cancel;
    }
    if (dy <= -threshold && dy.abs() > dx.abs()) {
      return VoiceGestureDecision.lock;
    }
    if (dy >= threshold) return VoiceGestureDecision.cancel;
    return VoiceGestureDecision.hold;
  }

  bool mayRelease(Duration start, Duration end) =>
      end >= start && end - start >= minimumHold;
}
