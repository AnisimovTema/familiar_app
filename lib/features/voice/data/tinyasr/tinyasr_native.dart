import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';

import 'tinyasr_types.dart';

/// Supplied only by an explicitly authorized test/package composition root,
/// not a user-entered path, download, manifest fetched from a URL or preference.
class TinyAsrArtifact {
  const TinyAsrArtifact(this.path, this.sha256, this.bytes);
  final String path, sha256;
  final int bytes;
  void verify(int maxBytes) {
    try {
      final file = File(path);
      if (!file.isAbsolute ||
          path.contains('\x00') ||
          file.resolveSymbolicLinksSync() != path ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256) ||
          bytes <= 0 ||
          bytes > maxBytes ||
          file.statSync().type != FileSystemEntityType.file ||
          file.lengthSync() != bytes) {
        throw const FormatException();
      }
      // Hash through a bounded stream; do not copy all model bytes into RAM.
      final digest = AccumulatorSink<Digest>();
      final input = sha256Converter.startChunkedConversion(digest);
      final handle = file.openSync();
      try {
        var read = 0;
        while (read < bytes) {
          final data = handle.readSync((bytes - read).clamp(0, 65536));
          if (data.isEmpty) throw const FormatException();
          read += data.length;
          input.add(data);
        }
        if (handle.readByteSync() != -1) throw const FormatException();
        input.close();
      } finally {
        handle.closeSync();
      }
      if (digest.events.single.toString() != sha256 ||
          file.lengthSync() != bytes) {
        throw const FormatException();
      }
    } catch (_) {
      throw const TinyAsrFailure(TinyAsrFailureKind.artifact);
    }
  }
}

// Import alias is unnecessary for the artifact field named sha256.
final sha256Converter = sha256;

class AccumulatorSink<T> implements Sink<T> {
  final events = <T>[];
  @override
  void add(T data) => events.add(data);
  @override
  void close() {}
}

class TinyAsrLabArtifacts {
  const TinyAsrLabArtifacts({
    required this.library,
    required this.recognizer,
    required this.vad,
    required this.abi,
  });
  final TinyAsrArtifact library, recognizer, vad;
  final Abi abi;
  void verify() {
    verifyLibrary();
    if (recognizer.bytes != 38257705 ||
        recognizer.sha256 !=
            '78ab8bfdf294829dcc804ec9403283bb9ce4e69483ea59812c49ea5934b7ee69' ||
        vad.bytes != 2204103 ||
        vad.sha256 !=
            'f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31') {
      throw const TinyAsrFailure(TinyAsrFailureKind.artifact);
    }
    recognizer.verify(2 * 1024 * 1024 * 1024);
    vad.verify(64 * 1024 * 1024);
  }

  void verifyLibrary() {
    if (Abi.current() != abi ||
        (abi != Abi.windowsX64 && abi != Abi.linuxX64)) {
      throw const TinyAsrFailure(TinyAsrFailureKind.unavailable);
    }
    final approvedHash = abi == Abi.windowsX64
        ? 'f9c795b180f8c8ea3d2ece636228734f2799a051c2b3e9067124a5bec5f48030'
        : '9a1e04b0249b7199713ddfe20c131806efe95b1eaa843430ce43727a185a12fa';
    if (library.sha256 != approvedHash) {
      throw const TinyAsrFailure(TinyAsrFailureKind.artifact);
    }
    // Files must already be in trusted read-only/private immutable storage.
    // Hashing alone cannot defend against concurrent replacement by an attacker.
    library.verify(64 * 1024 * 1024);
  }
}

/// Only used inside the one serial recognition worker. No pointer crosses it.
abstract interface class TinyAsrNativeSession {
  String push(Float32List samples);
  String finish();
  void close();
}

abstract interface class TinyAsrNativeModel {
  List<String> get languages;
  TinyAsrNativeSession start(String language);
  void close();
}

final class _Models extends Opaque {}

final class _Session extends Opaque {}

class _Bindings {
  _Bindings(this.library)
    : version = library.lookupFunction<Uint32 Function(), int Function()>(
        'tinyasr_version',
      ),
      load = library
          .lookupFunction<
            Pointer<_Models> Function(
              Pointer<Utf8>,
              Pointer<Utf8>,
              Pointer<Uint8>,
              Size,
            ),
            Pointer<_Models> Function(
              Pointer<Utf8>,
              Pointer<Utf8>,
              Pointer<Uint8>,
              int,
            )
          >('tinyasr_load_file'),
      free = library
          .lookupFunction<
            Void Function(Pointer<_Models>),
            void Function(Pointer<_Models>)
          >('tinyasr_free'),
      count = library
          .lookupFunction<
            Uint32 Function(Pointer<_Models>),
            int Function(Pointer<_Models>)
          >('tinyasr_lang_count'),
      lang = library
          .lookupFunction<
            Pointer<Uint8> Function(Pointer<_Models>, Uint32),
            Pointer<Uint8> Function(Pointer<_Models>, int)
          >('tinyasr_lang'),
      threads = library
          .lookupFunction<
            Void Function(Pointer<_Models>, Uint32),
            void Function(Pointer<_Models>, int)
          >('tinyasr_set_threads'),
      start = library
          .lookupFunction<
            Pointer<_Session> Function(
              Pointer<_Models>,
              Pointer<Utf8>,
              Pointer<NativeFunction<Double Function()>>,
              Uint32,
              Int32,
              Pointer<Uint8>,
              Size,
            ),
            Pointer<_Session> Function(
              Pointer<_Models>,
              Pointer<Utf8>,
              Pointer<NativeFunction<Double Function()>>,
              int,
              int,
              Pointer<Uint8>,
              int,
            )
          >('tinyasr_session_new'),
      push = library
          .lookupFunction<
            Pointer<Uint8> Function(Pointer<_Session>, Pointer<Float>, Size),
            Pointer<Uint8> Function(Pointer<_Session>, Pointer<Float>, int)
          >('tinyasr_session_push'),
      finish = library
          .lookupFunction<
            Pointer<Uint8> Function(Pointer<_Session>),
            Pointer<Uint8> Function(Pointer<_Session>)
          >('tinyasr_session_finish'),
      sessionFree = library
          .lookupFunction<
            Void Function(Pointer<_Session>),
            void Function(Pointer<_Session>)
          >('tinyasr_session_free');
  final DynamicLibrary library;
  bool _closed = false;
  void close() {
    if (_closed) return;
    _closed = true;
    library.close();
  }

  final int Function() version;
  final Pointer<_Models> Function(
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Uint8>,
    int,
  )
  load;
  final void Function(Pointer<_Models>) free;
  final int Function(Pointer<_Models>) count;
  final Pointer<Uint8> Function(Pointer<_Models>, int) lang;
  final void Function(Pointer<_Models>, int) threads;
  final Pointer<_Session> Function(
    Pointer<_Models>,
    Pointer<Utf8>,
    Pointer<NativeFunction<Double Function()>>,
    int,
    int,
    Pointer<Uint8>,
    int,
  )
  start;
  final Pointer<Uint8> Function(Pointer<_Session>, Pointer<Float>, int) push;
  final Pointer<Uint8> Function(Pointer<_Session>) finish;
  final void Function(Pointer<_Session>) sessionFree;
}

/// Copy borrowed C strings immediately, no free of the library-owned pointer.
String copyBorrowedTinyAsrUtf8(Pointer<Uint8> p, int limit) {
  if (p == nullptr) throw const TinyAsrFailure(TinyAsrFailureKind.protocol);
  try {
    final bytes = BytesBuilder(copy: false);
    for (var i = 0; i < limit; i++) {
      final byte = p[i];
      if (byte == 0) return utf8.decode(bytes.takeBytes());
      bytes.addByte(byte);
    }
  } catch (_) {
    throw const TinyAsrFailure(TinyAsrFailureKind.protocol);
  }
  throw const TinyAsrFailure(TinyAsrFailureKind.protocol);
}

class TinyAsrFfiModel implements TinyAsrNativeModel {
  TinyAsrFfiModel._(this._b, this._model);
  final _Bindings _b;
  Pointer<_Models> _model;
  bool _child = false;
  static TinyAsrFfiModel openLab(TinyAsrLabArtifacts artifacts) {
    artifacts.verify();
    final b = _openBindings(artifacts.library.path);
    try {
      return using((arena) {
        final asr = artifacts.recognizer.path.toNativeUtf8(allocator: arena);
        final vad = artifacts.vad.path.toNativeUtf8(allocator: arena);
        final error = arena<Uint8>(512);
        error.asTypedList(512).fillRange(0, 512, 0);
        final m = b.load(asr, vad, error, 512);
        if (m == nullptr) {
          copyBorrowedTinyAsrUtf8(error, 512);
          throw const TinyAsrFailure(TinyAsrFailureKind.model);
        }
        final model = TinyAsrFfiModel._(b, m);
        try {
          b.threads(m, 1);
          model.languages;
          return model;
        } catch (_) {
          model.close();
          rethrow;
        }
      });
    } catch (_) {
      b.close();
      rethrow;
    }
  }

  static _Bindings _openBindings(String path) {
    DynamicLibrary? library;
    try {
      library = DynamicLibrary.open(path);
      final b = _Bindings(library);
      if (b.version() != 10) throw const FormatException();
      return b;
    } catch (_) {
      library?.close();
      throw const TinyAsrFailure(TinyAsrFailureKind.abi);
    }
  }

  /// Diagnostic used off the UI isolate; no model, capture or session created.
  static int probeAbiLab(TinyAsrLabArtifacts artifacts) {
    artifacts.verifyLibrary();
    final b = _openBindings(artifacts.library.path);
    try {
      return b.version();
    } finally {
      b.close();
    }
  }

  void _requireOpen() {
    if (_model == nullptr) {
      throw const TinyAsrFailure(TinyAsrFailureKind.lifecycle);
    }
  }

  @override
  List<String> get languages {
    _requireOpen();
    final n = _b.count(_model);
    if (n <= 0 || n > 1024) {
      throw const TinyAsrFailure(TinyAsrFailureKind.protocol);
    }
    return List.unmodifiable(
      List.generate(n, (i) => copyBorrowedTinyAsrUtf8(_b.lang(_model, i), 256)),
    );
  }

  @override
  TinyAsrNativeSession start(String language) {
    _requireOpen();
    if (_child) throw const TinyAsrFailure(TinyAsrFailureKind.busy);
    if (!languages.contains(language) || language.contains('\x00')) {
      throw const TinyAsrFailure(TinyAsrFailureKind.language);
    }
    final lang = language.toNativeUtf8(allocator: calloc);
    final err = calloc<Uint8>(512);
    try {
      final s = _b.start(_model, lang, nullptr, 4, 0, err, 512);
      if (s == nullptr) {
        copyBorrowedTinyAsrUtf8(err, 512);
        throw const TinyAsrFailure(TinyAsrFailureKind.model);
      }
      _child = true;
      return _FfiSession(_b, s, () => _child = false);
    } finally {
      calloc.free(lang);
      calloc.free(err);
    }
  }

  @override
  void close() {
    if (_child) throw const TinyAsrFailure(TinyAsrFailureKind.lifecycle);
    if (_model != nullptr) {
      final m = _model;
      _model = nullptr;
      try {
        _b.free(m);
      } finally {
        _b.close();
      }
    }
  }
}

class _FfiSession implements TinyAsrNativeSession {
  _FfiSession(this.b, this._session, this.onClose);
  final _Bindings b;
  Pointer<_Session> _session;
  final void Function() onClose;
  bool _finished = false;
  void _check() {
    if (_session == nullptr || _finished) {
      throw const TinyAsrFailure(TinyAsrFailureKind.lifecycle);
    }
  }

  @override
  String push(Float32List samples) {
    _check();
    if (samples.isEmpty ||
        samples.length > TinyAsrPcm16.maxSamples ||
        samples.any((v) => !v.isFinite || v < -1 || v > 1)) {
      throw const TinyAsrFailure(TinyAsrFailureKind.pcm);
    }
    final p = calloc<Float>(samples.length);
    try {
      p.asTypedList(samples.length).setAll(0, samples);
      return copyBorrowedTinyAsrUtf8(
        b.push(_session, p, samples.length),
        TinyAsrEvents.maxJsonBytes,
      );
    } finally {
      calloc.free(p);
    }
  }

  @override
  String finish() {
    _check();
    _finished = true;
    return copyBorrowedTinyAsrUtf8(
      b.finish(_session),
      TinyAsrEvents.maxJsonBytes,
    );
  }

  @override
  void close() {
    if (_session != nullptr) {
      b.sessionFree(_session);
      _session = nullptr;
      onClose();
    }
  }
}
