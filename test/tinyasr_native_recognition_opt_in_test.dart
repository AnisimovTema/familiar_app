import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:familiar/features/voice/data/tinyasr/tinyasr_native.dart';
import 'package:familiar/features/voice/data/tinyasr/tinyasr_types.dart';
import 'package:familiar/features/voice/data/tinyasr/tinyasr_worker.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';

const _reference =
    'Проверяем голосовую связь. Сегодня ассистентка читает короткое сообщение.';
const _waveSha =
    'f0b6bec423a20db455c37e7b3fbd6a7ee03ae2035cec365ab7f17bb40d4cca81';

// Only the independently generated, pinned synthetic fixture is accepted.
Uint8List _readFixture(String path) {
  TinyAsrArtifact(path, _waveSha, 184364).verify(1024 * 1024);
  final wav = File(path).readAsBytesSync();
  final d = ByteData.sublistView(wav);
  String tag(int start) => String.fromCharCodes(wav.sublist(start, start + 4));
  expect(tag(0), 'RIFF');
  expect(d.getUint32(4, Endian.little) + 8, wav.length);
  expect(tag(8), 'WAVE');
  bool fmt = false;
  Uint8List? pcm;
  int offset = 12;
  while (offset < wav.length) {
    expect(offset + 8, lessThanOrEqualTo(wav.length));
    final kind = tag(offset), size = d.getUint32(offset + 4, Endian.little);
    final start = offset + 8, end = start + size, next = end + (size & 1);
    expect(next, lessThanOrEqualTo(wav.length));
    if (kind == 'fmt ') {
      expect(fmt, false);
      expect(size, greaterThanOrEqualTo(16));
      fmt = true;
      expect(d.getUint16(start, Endian.little), 1);
      expect(d.getUint16(start + 2, Endian.little), 1);
      expect(d.getUint32(start + 4, Endian.little), 16000);
      expect(d.getUint32(start + 8, Endian.little), 32000);
      expect(d.getUint16(start + 12, Endian.little), 2);
      expect(d.getUint16(start + 14, Endian.little), 16);
    } else if (kind == 'data') {
      expect(pcm, isNull);
      expect(size.isEven, true);
      expect(size, greaterThan(0));
      pcm = Uint8List.sublistView(wav, start, end);
    }
    offset = next;
  }
  expect(fmt, true);
  expect(pcm, isNotNull);
  expect(pcm!.length, 92160 * 2);
  return pcm;
}

class _Observation {
  final words = <TinyAsrWord>[];
  int partials = 0, commits = 0, eou = 0;
  void add(List<TinyAsrEvent> events) {
    for (final event in events) {
      switch (event) {
        case TinyAsrCommit():
          words.addAll(event.words);
          commits++;
        case TinyAsrReplace():
          words
            ..clear()
            ..addAll(event.words);
        case TinyAsrPartial():
          partials++;
        case TinyAsrEndOfUtterance():
          eou++;
      }
    }
  }

  String get text {
    final buffer = StringBuffer();
    for (final w in words) {
      if (buffer.isNotEmpty && !w.join) buffer.write(' ');
      buffer.write(w.text);
    }
    return buffer.toString();
  }
}

TinyAsrPcm16 _chunk(Uint8List bytes) =>
    TinyAsrPcm16(bytes, sampleRate: 16000, channels: 1);
Future<_Observation> _recognize(
  TinyAsrLabRecognizer recognizer,
  Uint8List pcm,
) async {
  final gen = await recognizer.start('ru');
  final observation = _Observation();
  for (var i = 0; i < pcm.length; i += 640) {
    final end = (i + 640).clamp(0, pcm.length);
    observation.add(
      await recognizer.push(gen, _chunk(Uint8List.sublistView(pcm, i, end))),
    );
  }
  observation.add(await recognizer.finish(gen));
  return observation;
}

void main() {
  final env = Platform.environment;
  final library = env['FAMILIAR_TINYASR_LINUX_LIBRARY'];
  final model = env['FAMILIAR_TINYASR_MODEL'];
  final vad = env['FAMILIAR_TINYASR_VAD'];
  final wav = env['FAMILIAR_TINYASR_SYNTHETIC_RU_WAV'];
  test(
    'actual Linux Dart FFI isolate: exact synthetic RU recognition, silence, cancellation and clean reuse',
    () async {
      final pcm = _readFixture(wav!);
      final artifacts = TinyAsrLabArtifacts(
        library: TinyAsrArtifact(
          library!,
          '9a1e04b0249b7199713ddfe20c131806efe95b1eaa843430ce43727a185a12fa',
          1591240,
        ),
        recognizer: TinyAsrArtifact(
          model!,
          '78ab8bfdf294829dcc804ec9403283bb9ce4e69483ea59812c49ea5934b7ee69',
          38257705,
        ),
        vad: TinyAsrArtifact(
          vad!,
          'f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31',
          2204103,
        ),
        abi: Abi.linuxX64,
      );
      final load = Stopwatch()..start();
      final worker = await TinyAsrIsolateWorker.openLab(artifacts);
      load.stop();
      final recognizer = TinyAsrLabRecognizer(worker);
      try {
        expect(await worker.languages(), contains('ru'));
        final clock = Stopwatch()..start();
        final speech = await _recognize(recognizer, pcm);
        clock.stop();
        expect(speech.text, _reference);
        expect(speech.words, hasLength(8));
        expect(speech.partials, greaterThan(0));
        expect(speech.commits, greaterThan(0));
        expect(speech.eou, greaterThan(0));
        // Actual inference acceptance, not live latency or a remote action.
        debugPrint(
          'TinyASR ABI10 synthetic RU exact; 16000Hz PCM, 92160 samples, load_ms=${load.elapsedMilliseconds}, decode_and_ipc_ms=${clock.elapsedMilliseconds}, partial=${speech.partials}, commit=${speech.commits}, eou=${speech.eou}',
        );
        final silence = await _recognize(recognizer, Uint8List(96000));
        expect(silence.text, isEmpty);
        expect(silence.words, isEmpty);
        // A context change while real native work is queued/in flight invalidates
        // the result before waiting, with no recognition transport or send path.
        final cancelled = await recognizer.start('ru');
        final late = recognizer.push(
          cancelled,
          _chunk(Uint8List.sublistView(pcm, 0, 32000)),
        );
        final rejected = expectLater(
          late,
          throwsA(
            isA<TinyAsrFailure>().having(
              (e) => e.kind,
              'kind',
              TinyAsrFailureKind.cancelled,
            ),
          ),
        );
        await recognizer.cancel(cancelled);
        await rejected;
        await expectLater(
          recognizer.finish(cancelled),
          throwsA(
            isA<TinyAsrFailure>().having(
              (e) => e.kind,
              'kind',
              TinyAsrFailureKind.cancelled,
            ),
          ),
        );
        expect((await _recognize(recognizer, pcm)).text, _reference);
      } finally {
        await recognizer.close();
      }
      await recognizer.close();
    },
    skip:
        [library, model, vad, wav].contains(null) ||
            Abi.current() != Abi.linuxX64
        ? 'Opt-in exact Linux native model/VAD/synthetic fixture not configured'
        : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
