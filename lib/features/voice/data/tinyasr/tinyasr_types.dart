import 'dart:convert';
import 'dart:typed_data';

enum TinyAsrFailureKind {
  unavailable,
  artifact,
  abi,
  model,
  language,
  pcm,
  busy,
  cancelled,
  protocol,
  lifecycle,
}

class TinyAsrFailure implements Exception {
  const TinyAsrFailure(this.kind);
  final TinyAsrFailureKind kind;
  @override
  String toString() => 'TinyAsrFailure(${kind.name})';
}

/// Inputs are raw signed PCM16 little endian, not a WAV/container. No implicit
/// resampling/downmixing: caller must explicitly supply the verified format.
class TinyAsrPcm16 {
  factory TinyAsrPcm16(
    Uint8List bytes, {
    required int sampleRate,
    required int channels,
  }) {
    if (sampleRate != 16000 ||
        channels != 1 ||
        bytes.isEmpty ||
        bytes.length.isOdd ||
        bytes.length > maxSamples * 2) {
      throw const TinyAsrFailure(TinyAsrFailureKind.pcm);
    }
    return TinyAsrPcm16._(Uint8List.fromList(bytes), sampleRate, channels);
  }
  TinyAsrPcm16._(this._bytes, this.sampleRate, this.channels);
  static const maxSamples = 16000; // one second maximum per request
  final int sampleRate, channels;
  final Uint8List _bytes;
  int get samples => _bytes.length ~/ 2;
  Float32List toFloat32() {
    final input = ByteData.sublistView(_bytes);
    return Float32List.fromList(
      List.generate(
        samples,
        (i) => input.getInt16(i * 2, Endian.little) / 32768.0,
      ),
    );
  }
}

class TinyAsrWord {
  const TinyAsrWord(this.text, this.start, this.end, this.join);
  final String text;
  final double start, end;
  final bool join;
}

sealed class TinyAsrEvent {
  const TinyAsrEvent();
}

class TinyAsrCommit extends TinyAsrEvent {
  const TinyAsrCommit(this.words);
  final List<TinyAsrWord> words;
}

class TinyAsrReplace extends TinyAsrEvent {
  const TinyAsrReplace(this.words);
  final List<TinyAsrWord> words;
}

class TinyAsrPartial extends TinyAsrEvent {
  const TinyAsrPartial(this.open, this.tail);
  final List<TinyAsrWord> open, tail;
}

class TinyAsrEndOfUtterance extends TinyAsrEvent {
  const TinyAsrEndOfUtterance(this.at, this.probability);
  final double at, probability;
}

/// Recognition is never an action, approval or chat transport. Consumers must
/// provide their own explicit user send; neither EOU nor commit implies one.
class TinyAsrEvents {
  static const maxJsonBytes = 1024 * 1024;
  static List<TinyAsrEvent> decode(String source) {
    try {
      if (source.length > maxJsonBytes) throw const FormatException();
      final value = jsonDecode(source);
      if (value is! List || value.length > 4096) throw const FormatException();
      return List.unmodifiable(
        value.map((item) {
          final row = _map(item);
          switch (row['type']) {
            case 'commit':
              _keys(row, {'type', 'words'});
              return TinyAsrCommit(_words(row['words']));
            case 'replace':
              _keys(row, {'type', 'words'});
              return TinyAsrReplace(_words(row['words']));
            case 'partial':
              _keys(row, {'type', 'open', 'tail'});
              return TinyAsrPartial(_words(row['open']), _words(row['tail']));
            case 'eou':
              _keys(row, {'type', 'at', 'p'});
              final p = _number(row['p']);
              if (p > 1) throw const FormatException();
              return TinyAsrEndOfUtterance(_number(row['at']), p);
            default:
              throw const FormatException();
          }
        }),
      );
    } catch (_) {
      throw const TinyAsrFailure(TinyAsrFailureKind.protocol);
    }
  }

  static Map<String, Object?> _map(Object? v) =>
      v is Map<String, Object?> ? v : throw const FormatException();
  static void _keys(Map<String, Object?> row, Set<String> keys) {
    if (row.length != keys.length || !row.keys.every(keys.contains)) {
      throw const FormatException();
    }
  }

  static double _number(Object? v) {
    if (v is! num || !v.isFinite || v < 0) throw const FormatException();
    return v.toDouble();
  }

  static List<TinyAsrWord> _words(Object? v) {
    if (v is! List || v.length > 4096) throw const FormatException();
    return List.unmodifiable(
      v.map((item) {
        final row = _map(item);
        _keys(row, {
          'text',
          'start',
          'end',
          if (row.containsKey('join')) 'join',
        });
        final text = row['text'];
        final join = row['join'];
        final start = _number(row['start']), end = _number(row['end']);
        if (text is! String ||
            text.isEmpty ||
            text.length > 4096 ||
            end < start ||
            (row.containsKey('join') && join is! bool)) {
          throw const FormatException();
        }
        return TinyAsrWord(text, start, end, join == true);
      }),
    );
  }
}
