import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:familiar/features/voice/data/tinyasr/tinyasr_native.dart';
import 'package:familiar/features/voice/data/tinyasr/tinyasr_types.dart';
import 'package:familiar/features/voice/data/tinyasr/tinyasr_worker.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher fails(TinyAsrFailureKind kind) =>
    throwsA(isA<TinyAsrFailure>().having((e) => e.kind, 'kind', kind));
TinyAsrPcm16 pcm() =>
    TinyAsrPcm16(Uint8List(640), sampleRate: 16000, channels: 1);
const wire =
    '[{"type":"partial","open":[{"text":"hello","start":0,"end":0.4}],"tail":[]},{"type":"eou","at":0.5,"p":0.93},{"type":"commit","words":[{"text":"world","start":0.5,"end":1,"join":true}]}]';

class FakeModel implements TinyAsrNativeModel {
  final log = <String>[];
  final session = FakeSession();
  @override
  List<String> get languages => ['ru', 'en'];
  @override
  TinyAsrNativeSession start(String language) {
    log.add('start:$language');
    session.log = log;
    return session;
  }

  @override
  void close() {
    log.add('model.close');
  }
}

class FakeSession implements TinyAsrNativeSession {
  List<String> log = [];
  String next = wire;
  @override
  String push(Float32List samples) {
    log.add('push:${samples.length}');
    return next;
  }

  @override
  String finish() {
    log.add('finish');
    return next;
  }

  @override
  void close() {
    log.add('session.close');
  }
}

class DeferredWorker implements TinyAsrWorkerPort {
  final log = <String>[];
  Completer<List<TinyAsrEvent>>? pending;
  Completer<void>? starting;
  @override
  Future<List<String>> languages() async => ['en'];
  @override
  Future<void> start(int generation, String language) async {
    log.add('start:$generation');
    await starting?.future;
  }

  @override
  Future<List<TinyAsrEvent>> push(int generation, Float32List samples) {
    log.add('push:$generation:${samples.length}');
    return (pending = Completer()).future;
  }

  @override
  Future<List<TinyAsrEvent>> finish(int generation) async {
    log.add('finish:$generation');
    return TinyAsrEvents.decode(wire);
  }

  @override
  Future<void> cancel(int generation) async {
    log.add('cancel:$generation');
  }

  @override
  Future<void> close() async {
    log.add('close');
  }
}

void main() {
  test(
    'canonical PCM little endian signed normalization and immutable copy',
    () {
      final bytes = Uint8List.fromList([0, 128, 255, 255, 0, 0, 255, 127]);
      final chunk = TinyAsrPcm16(bytes, sampleRate: 16000, channels: 1);
      bytes.fillRange(0, bytes.length, 0);
      expect(chunk.toFloat32(), [-1, -1 / 32768, 0, 32767 / 32768]);
    },
  );
  test(
    'reject malformed or implicit resampling/downmixing and oversized chunks',
    () {
      for (final v in [
        (Uint8List(0), 16000, 1),
        (Uint8List(1), 16000, 1),
        (Uint8List(32002), 16000, 1),
        (Uint8List(2), 24000, 1),
        (Uint8List(2), 16000, 2),
      ]) {
        expect(
          () => TinyAsrPcm16(v.$1, sampleRate: v.$2, channels: v.$3),
          fails(TinyAsrFailureKind.pcm),
        );
      }
    },
  );
  test(
    'decode exact partial, EOU probability and final word; no action state',
    () {
      final result = TinyAsrEvents.decode(wire);
      expect((result[0] as TinyAsrPartial).open.single.text, 'hello');
      expect((result[1] as TinyAsrEndOfUtterance).probability, 0.93);
      expect((result[2] as TinyAsrCommit).words.single.join, true);
      expect(
        TinyAsrEvents.decode('[{"type":"replace","words":[]}]').single,
        isA<TinyAsrReplace>(),
      );
      expect(TinyAsrEvents.decode('[]'), isEmpty);
    },
  );
  test(
    'invalid/unknown native JSON cannot be treated as valid recognition',
    () {
      for (final value in [
        'null',
        '{}',
        '[{"type":"send"}]',
        '[{"type":"eou","at":0,"p":2}]',
        '[{"type":"eou","at":-1,"p":0.9}]',
        '[{"type":"commit","words":[{"text":"x","start":1,"end":0}]}]',
        '[{"type":"commit","words":[{"text":"x","start":0,"end":1,"join":"true"}]}]',
        '[{"type":"eou","at":0,"p":1,"approved":true}]',
      ]) {
        expect(
          () => TinyAsrEvents.decode(value),
          fails(TinyAsrFailureKind.protocol),
        );
      }
    },
  );
  test('worker owns one child, finish once then frees child then model', () {
    final model = FakeModel();
    final engine = TinyAsrWorkerEngine(model);
    expect(() => engine.start(1, 'xx'), fails(TinyAsrFailureKind.language));
    engine.start(1, 'ru');
    expect(() => engine.start(2, 'en'), fails(TinyAsrFailureKind.lifecycle));
    expect(engine.push(1, pcm().toFloat32()), hasLength(3));
    expect(engine.finish(1), hasLength(3));
    expect(() => engine.finish(1), fails(TinyAsrFailureKind.lifecycle));
    expect(() => engine.start(1, 'en'), fails(TinyAsrFailureKind.lifecycle));
    engine.close();
    engine.close();
    expect(model.log, [
      'start:ru',
      'push:320',
      'finish',
      'session.close',
      'model.close',
    ]);
  });
  test(
    'invalid reply or float closes child, other generation cannot touch it',
    () {
      final model = FakeModel();
      final engine = TinyAsrWorkerEngine(model);
      engine.start(1, 'en');
      expect(
        () => engine.push(2, Float32List(1)),
        fails(TinyAsrFailureKind.lifecycle),
      );
      model.session.next = '[{"type":"unknown"}]';
      expect(
        () => engine.push(1, Float32List(1)),
        fails(TinyAsrFailureKind.protocol),
      );
      engine.start(2, 'en');
      expect(
        () => engine.push(2, Float32List.fromList([double.nan])),
        fails(TinyAsrFailureKind.pcm),
      );
      engine.close();
      expect(model.log, [
        'start:en',
        'push:1',
        'session.close',
        'start:en',
        'session.close',
        'model.close',
      ]);
    },
  );
  test('utterance bounded, no unbounded native PCM queue', () {
    final model = FakeModel();
    model.session.next = '[]';
    final engine = TinyAsrWorkerEngine(model);
    engine.start(1, 'en');
    final sec = Float32List(16000);
    for (var i = 0; i < 120; i++) {
      engine.push(1, sec);
    }
    expect(() => engine.push(1, sec), fails(TinyAsrFailureKind.pcm));
    engine.close();
    expect(model.log.last, 'model.close');
  });
  test('cancel generation discards late events and waits before next start', () async {
    final worker = DeferredWorker();
    final recognizer = TinyAsrLabRecognizer(worker);
    final g = await recognizer.start('en');
    final push = recognizer.push(g, pcm());
    final dropped = expectLater(push, fails(TinyAsrFailureKind.cancelled));
    await expectLater(
      recognizer.push(g, pcm()),
      fails(TinyAsrFailureKind.busy),
    );
    await expectLater(recognizer.finish(g), fails(TinyAsrFailureKind.busy));
    final cancel = recognizer.cancel(g);
    await expectLater(recognizer.start('en'), fails(TinyAsrFailureKind.busy));
    worker.pending!.complete(
      TinyAsrEvents.decode(
        '[${wire.substring(1, wire.length - 1)},${wire.substring(1, wire.length - 1)}]',
      ),
    );
    await dropped;
    await cancel;
    final g2 = await recognizer.start('en');
    expect(g2, g + 1);
    await expectLater(
      recognizer.push(g, pcm()),
      fails(TinyAsrFailureKind.cancelled),
    );
    expect(await recognizer.finish(g2), hasLength(3));
    await recognizer.close();
    expect(worker.log, [
      'start:1',
      'push:1:320',
      'cancel:1',
      'start:2',
      'finish:2',
      'close',
    ]);
  });
  test('close waits pending start and generation cannot survive app/session disposal', () async {
    final worker = DeferredWorker()..starting = Completer<void>();
    final recognizer = TinyAsrLabRecognizer(worker);
    final startup = recognizer.start('en');
    final dropped = expectLater(startup, fails(TinyAsrFailureKind.cancelled));
    final close = recognizer.close();
    worker.starting!.complete();
    await dropped;
    await close;
    await recognizer.close();
    expect(worker.log, ['start:1', 'cancel:1', 'close']);
    await expectLater(recognizer.start('en'), fails(TinyAsrFailureKind.busy));
  });
  test('borrowed UTF8 is an immediate managed copy, malformed rejected', () {
    final p = calloc<Uint8>(16);
    try {
      p.asTypedList(16).setAll(0, [0xd0, 0xb0, 0]);
      final copied = copyBorrowedTinyAsrUtf8(p, 16);
      p.asTypedList(16).fillRange(0, 16, 0x78);
      expect(copied, 'а');
      expect(
        () => copyBorrowedTinyAsrUtf8(p, 16),
        fails(TinyAsrFailureKind.protocol),
      );
      p.asTypedList(16).setAll(0, [0xff, 0]);
      expect(
        () => copyBorrowedTinyAsrUtf8(p, 16),
        fails(TinyAsrFailureKind.protocol),
      );
    } finally {
      calloc.free(p);
    }
  });
  test(
    'actual isolate messages with pure fixture session and graceful exit',
    () async {
      final worker = await TinyAsrIsolateWorker.openFixtureForTesting(
        FakeModel.new,
      );
      expect(await worker.languages(), ['ru', 'en']);
      final recognizer = TinyAsrLabRecognizer(worker);
      try {
        final first = await recognizer.start('en');
        expect(await recognizer.push(first, pcm()), hasLength(3));
        await recognizer.cancel(first);
        final second = await recognizer.start('ru');
        expect(second, first + 1);
        expect(await recognizer.finish(second), hasLength(3));
      } finally {
        await recognizer.close();
      }
      await recognizer.close();
    },
  );
  test('finish error frees child once and model once', () {
    final model = FakeModel();
    final engine = TinyAsrWorkerEngine(model);
    engine.start(1, 'ru');
    model.session.next = 'invalid';
    expect(() => engine.finish(1), fails(TinyAsrFailureKind.protocol));
    engine.cancel(1);
    engine.close();
    engine.close();
    expect(model.log, ['start:ru', 'finish', 'session.close', 'model.close']);
  });
  test('duplicate EOU and commit are recognition events only', () {
    final events = TinyAsrEvents.decode(
      '[${wire.substring(1, wire.length - 1)},${wire.substring(1, wire.length - 1)}]',
    );
    expect(events.whereType<TinyAsrEndOfUtterance>(), hasLength(2));
    expect(events.whereType<TinyAsrCommit>(), hasLength(2));
    // No action/approval/transport operation exists in this sealed event set;
    // repeated words are not deduplicated as they may be genuine repetitions.
    expect(
      events.every(
        (e) =>
            e is TinyAsrPartial ||
            e is TinyAsrEndOfUtterance ||
            e is TinyAsrCommit,
      ),
      isTrue,
    );
  });
  test('artifact hash/length/path gate before native load', () async {
    final directory = await Directory.systemTemp.createTemp('tinyasr-fixture-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/library.bin')
      ..writeAsStringSync('synthetic');
    final path = file.resolveSymbolicLinksSync();
    final digest = sha256.convert(utf8.encode('synthetic')).toString();
    TinyAsrArtifact(path, digest, 9).verify(64);
    for (final artifact in [
      TinyAsrArtifact(path, '0' * 64, 9),
      TinyAsrArtifact(path, digest, 8),
      TinyAsrArtifact('relative', digest, 9),
    ]) {
      expect(() => artifact.verify(64), fails(TinyAsrFailureKind.artifact));
    }
    final changed = TinyAsrArtifact(path, '0' * 64, 9);
    final artifacts = TinyAsrLabArtifacts(
      library: changed,
      recognizer: changed,
      vad: changed,
      abi: Abi.current(),
    );
    if (Abi.current() == Abi.linuxX64 || Abi.current() == Abi.windowsX64) {
      // Actual worker startup via isolate; invalid input never loads native code.
      await expectLater(
        TinyAsrIsolateWorker.openLab(artifacts),
        fails(TinyAsrFailureKind.artifact),
      );
    } else {
      await expectLater(
        TinyAsrIsolateWorker.openLab(artifacts),
        fails(TinyAsrFailureKind.unavailable),
      );
    }
  });
}
