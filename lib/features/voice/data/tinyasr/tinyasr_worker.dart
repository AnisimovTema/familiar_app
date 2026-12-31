import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'tinyasr_native.dart';
import 'tinyasr_types.dart';

/// One model and at most one utterance, synchronous only inside its owner.
/// The test seam uses the same lifecycle and parser, never FFI raw pointers.
class TinyAsrWorkerEngine {
  TinyAsrWorkerEngine(this._model);
  final TinyAsrNativeModel _model;
  TinyAsrNativeSession? _session;
  bool _closed = false;
  int? _generation;
  int _lastGeneration = 0;
  int _totalSamples = 0;
  static const maxUtteranceSamples = 16000 * 120;
  List<String> get languages => _model.languages;
  void start(int generation, String language) {
    if (_closed || _session != null || generation <= _lastGeneration) {
      throw const TinyAsrFailure(TinyAsrFailureKind.lifecycle);
    }
    if (!languages.contains(language)) {
      throw const TinyAsrFailure(TinyAsrFailureKind.language);
    }
    _session = _model.start(language);
    _generation = generation;
    _lastGeneration = generation;
    _totalSamples = 0;
  }

  TinyAsrNativeSession _current(int generation) {
    final s = _session;
    if (s == null || _generation != generation || _closed) {
      throw const TinyAsrFailure(TinyAsrFailureKind.lifecycle);
    }
    return s;
  }

  List<TinyAsrEvent> push(int generation, Float32List samples) {
    final s = _current(generation);
    try {
      if (samples.isEmpty ||
          samples.length > TinyAsrPcm16.maxSamples ||
          samples.length + _totalSamples > maxUtteranceSamples ||
          samples.any((v) => !v.isFinite || v < -1 || v > 1)) {
        throw const TinyAsrFailure(TinyAsrFailureKind.pcm);
      }
      _totalSamples += samples.length;
      return TinyAsrEvents.decode(s.push(samples));
    } catch (_) {
      cancel(generation);
      rethrow;
    }
  }

  List<TinyAsrEvent> finish(int generation) {
    final s = _current(generation);
    try {
      return TinyAsrEvents.decode(s.finish());
    } finally {
      cancel(generation);
    }
  }

  void cancel(int generation) {
    if (_generation != generation) return;
    final child = _session;
    _session = null;
    _generation = null;
    child?.close();
  }

  void close() {
    if (_closed) return;
    try {
      if (_generation case final int g) cancel(g);
    } finally {
      _closed = true;
      _model.close();
    }
  }
}

/// Asynchronous serial worker seam; used only by the opt-in lab composition.
abstract interface class TinyAsrWorkerPort {
  Future<List<String>> languages();
  Future<void> start(int generation, String language);
  Future<List<TinyAsrEvent>> push(int generation, Float32List samples);
  Future<List<TinyAsrEvent>> finish(int generation);
  Future<void> cancel(int generation);
  Future<void> close();
}

/// Native handles are created, used and released only by this dedicated isolate.
/// No microphone, chat, auto-send, permission, persistent recording or network.
class TinyAsrIsolateWorker implements TinyAsrWorkerPort {
  TinyAsrIsolateWorker._(this._inbound, this._outbound);
  final SendPort _inbound;
  final ReceivePort _outbound;
  StreamSubscription<dynamic>? _responses;
  Completer<Object?>? _pending;
  bool _closed = false;
  bool _closing = false;

  static Future<TinyAsrIsolateWorker> openLab(TinyAsrLabArtifacts artifacts) =>
      _spawn(artifacts);

  /// Pure fixture constructor for exercising actual isolate messaging; no FFI
  /// model/pointer may be captured by this factory.
  static Future<TinyAsrIsolateWorker> openFixtureForTesting(
    TinyAsrNativeModel Function() factory,
  ) => _spawn(factory);

  static Future<TinyAsrIsolateWorker> _spawn(Object setup) async {
    final response = ReceivePort();
    final startup = Completer<SendPort>();
    TinyAsrIsolateWorker? worker;
    late final StreamSubscription<dynamic> responses;
    responses = response.listen((dynamic message) {
      if (worker == null) {
        if (startup.isCompleted) return;
        if (message is SendPort) {
          startup.complete(message);
        } else {
          startup.completeError(_failure(message));
        }
      } else {
        if (message == null || message is List) {
          worker._exited();
        } else {
          worker._receive(message);
        }
      }
    });
    try {
      await Isolate.spawn(
        _entry,
        (setup, response.sendPort),
        onExit: response.sendPort,
        // Never allow native/raw error strings to reach default console.
        onError: response.sendPort,
        errorsAreFatal: true,
        debugName: 'tinyasr-lab',
      );
      final port = await startup.future;
      worker = TinyAsrIsolateWorker._(port, response);
      worker._responses = responses;
      return worker;
    } catch (_) {
      await responses.cancel();
      response.close();
      rethrow;
    }
  }

  static TinyAsrFailure _failure(Object? value) => value is TinyAsrFailureKind
      ? TinyAsrFailure(value)
      : const TinyAsrFailure(TinyAsrFailureKind.protocol);
  void _receive(Object? message) {
    final pending = _pending;
    _pending = null;
    if (pending == null || pending.isCompleted) return;
    if (message case (true, final Object? result)) {
      pending.complete(result);
    } else if (message case (false, final Object? reason)) {
      pending.completeError(_failure(reason));
    } else {
      pending.completeError(const TinyAsrFailure(TinyAsrFailureKind.protocol));
    }
  }

  void _exited() {
    final pending = _pending;
    _pending = null;
    _closed = true;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(
        const TinyAsrFailure(TinyAsrFailureKind.unavailable),
      );
    }
    _outbound.close();
  }

  Future<Object?> _call(
    String command, [
    int generation = 0,
    Object? argument,
  ]) async {
    if (_closed || (_closing && command != 'close')) {
      throw const TinyAsrFailure(TinyAsrFailureKind.lifecycle);
    }
    if (_pending != null) throw const TinyAsrFailure(TinyAsrFailureKind.busy);
    final pending = _pending = Completer<Object?>();
    _inbound.send((command, generation, argument));
    return pending.future;
  }

  @override
  Future<List<String>> languages() async =>
      (await _call('languages') as List).cast<String>();
  @override
  Future<void> start(int generation, String language) async {
    await _call('start', generation, language);
  }

  @override
  Future<List<TinyAsrEvent>> push(int generation, Float32List samples) async {
    if (samples.isEmpty || samples.length > TinyAsrPcm16.maxSamples) {
      throw const TinyAsrFailure(TinyAsrFailureKind.pcm);
    }
    return (await _call('push', generation, samples) as List)
        .cast<TinyAsrEvent>();
  }

  @override
  Future<List<TinyAsrEvent>> finish(int generation) async =>
      (await _call('finish', generation) as List).cast<TinyAsrEvent>();
  @override
  Future<void> cancel(int generation) async {
    await _call('cancel', generation);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    if (_pending != null || _closing) {
      throw const TinyAsrFailure(TinyAsrFailureKind.busy);
    }
    _closing = true;
    try {
      await _call('close');
    } finally {
      _closed = true;
      await _responses?.cancel();
      _outbound.close();
    }
  }

  static void _entry((Object, SendPort) setup) {
    final (input, output) = setup;
    late final TinyAsrWorkerEngine engine;
    try {
      engine = TinyAsrWorkerEngine(switch (input) {
        final TinyAsrLabArtifacts artifacts => TinyAsrFfiModel.openLab(
          artifacts,
        ),
        final TinyAsrNativeModel Function() factory => factory(),
        _ => throw const TinyAsrFailure(TinyAsrFailureKind.protocol),
      });
    } catch (e) {
      output.send(
        e is TinyAsrFailure ? e.kind : TinyAsrFailureKind.unavailable,
      );
      return;
    }
    final commands = ReceivePort();
    output.send(commands.sendPort);
    commands.listen((dynamic message) {
      final (String command, int generation, Object? argument) =
          message as (String, int, Object?);
      try {
        Object? result;
        switch (command) {
          case 'languages':
            result = engine.languages;
          case 'start':
            engine.start(generation, argument as String);
          case 'push':
            result = engine.push(generation, argument as Float32List);
          case 'finish':
            result = engine.finish(generation);
          case 'cancel':
            engine.cancel(generation);
          case 'close':
            engine.close();
          default:
            throw const TinyAsrFailure(TinyAsrFailureKind.protocol);
        }
        // Exit with final message on same response channel, avoiding close ack
        // vs exit-port race. No isolate kill while a synchronous FFI call runs.
        if (command == 'close') {
          commands.close();
          Isolate.exit(output, (true, null));
        }
        output.send((true, result));
      } catch (e) {
        final reason = e is TinyAsrFailure
            ? e.kind
            : TinyAsrFailureKind.protocol;
        if (command == 'close') {
          commands.close();
          Isolate.exit(output, (false, reason));
        }
        output.send((false, reason));
      }
    });
  }
}

/// Session generation and backpressure. A cancelled operation may finish on the
/// worker but its late result is never delivered. At most one PCM chunk in
/// flight; producer must await or handle busy. No implicit sending of text.
class TinyAsrLabRecognizer {
  TinyAsrLabRecognizer(this._worker);
  final TinyAsrWorkerPort _worker;
  int _next = 0;
  int? _active;
  Future<void>? _pending, _cleanup;
  bool _closed = false;
  bool _faulted = false;
  Future<void>? _closing;

  Future<int> start(String language) async {
    if (_closed ||
        _faulted ||
        _active != null ||
        _pending != null ||
        _cleanup != null) {
      throw const TinyAsrFailure(TinyAsrFailureKind.busy);
    }
    final generation = ++_next;
    _active = generation;
    try {
      await _run(generation, () => _worker.start(generation, language));
      return generation;
    } catch (_) {
      if (_active == generation) _active = null;
      rethrow;
    }
  }

  Future<List<TinyAsrEvent>> push(int generation, TinyAsrPcm16 chunk) =>
      _run(generation, () => _worker.push(generation, chunk.toFloat32()));
  Future<List<TinyAsrEvent>> finish(int generation) async {
    try {
      return await _run(generation, () => _worker.finish(generation));
    } finally {
      if (_active == generation && _pending == null) _active = null;
    }
  }

  Future<T> _run<T>(int generation, Future<T> Function() call) async {
    if (_closed || _active != generation) {
      throw const TinyAsrFailure(TinyAsrFailureKind.cancelled);
    }
    if (_pending != null || _cleanup != null) {
      throw const TinyAsrFailure(TinyAsrFailureKind.busy);
    }
    final barrier = Completer<void>();
    _pending = barrier.future;
    try {
      final result = await call();
      if (_active != generation || _closed) {
        throw const TinyAsrFailure(TinyAsrFailureKind.cancelled);
      }
      return result;
    } catch (_) {
      if (_active != generation || _closed) {
        throw const TinyAsrFailure(TinyAsrFailureKind.cancelled);
      }
      _active = null;
      // Even if worker already closed its child after a protocol failure,
      // idempotent cancel makes the state explicit before another start.
      try {
        await _worker.cancel(generation);
      } catch (_) {
        _faulted = true;
        throw const TinyAsrFailure(TinyAsrFailureKind.lifecycle);
      }
      rethrow;
    } finally {
      _pending = null;
      barrier.complete();
    }
  }

  Future<void> cancel(int generation) async {
    if (_active != generation) {
      await _cleanup;
      return;
    }
    _active = null; // invalidate immediately, before waiting for native return
    final pending = _pending;
    final cleanup = Completer<void>();
    _cleanup = cleanup.future;
    try {
      await pending;
      await _worker.cancel(generation);
    } catch (_) {
      _faulted = true;
      throw const TinyAsrFailure(TinyAsrFailureKind.lifecycle);
    } finally {
      _cleanup = null;
      cleanup.complete();
    }
  }

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    _closed = true;
    try {
      if (_active case final int generation) await cancel(generation);
      await _pending;
      await _cleanup;
    } finally {
      await _worker.close();
    }
  }
}
