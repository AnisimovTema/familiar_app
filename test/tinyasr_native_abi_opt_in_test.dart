import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:familiar/features/voice/data/tinyasr/tinyasr_native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final path = Platform.environment['FAMILIAR_TINYASR_LINUX_LIBRARY'];
  test(
    'actual Linux ABI10 FFI symbol lookup and version, no model/session',
    () async {
      const expected =
          '9a1e04b0249b7199713ddfe20c131806efe95b1eaa843430ce43727a185a12fa';
      final lib = TinyAsrArtifact(path!, expected, 1591240);
      // Intentionally absent model files: this diagnostic verifies only library.
      // No model inference, invalid model load, microphone or user audio.
      final artifacts = TinyAsrLabArtifacts(
        library: lib,
        recognizer: lib,
        vad: lib,
        abi: Abi.linuxX64,
      );
      expect(
        await Isolate.run(() => TinyAsrFfiModel.probeAbiLab(artifacts)),
        10,
      );
    },
    skip: path == null || Abi.current() != Abi.linuxX64
        ? 'Opt-in exact Linux native library not configured'
        : false,
  );
}
