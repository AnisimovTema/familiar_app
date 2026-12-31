import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum DemoTransferDirection { upload, download }

enum DemoTransferPhase { idle, running, paused, complete, cancelled, failed }

class DemoTransferState {
  const DemoTransferState({
    this.direction,
    this.phase = DemoTransferPhase.idle,
    this.verifiedBytes = 0,
    this.totalBytes = 0,
  });
  final DemoTransferDirection? direction;
  final DemoTransferPhase phase;
  final int verifiedBytes, totalBytes;
  double get progress => totalBytes == 0 ? 0 : verifiedBytes / totalBytes;
}

/// A route-local, synthetic byte fixture. A paced preview copies and verifies
/// actual in-memory chunks, not a network transfer and not a save to a device.
/// No native permissions, picker, file path, storage, credential or endpoint.
class DemoTransferCubit extends Cubit<DemoTransferState> {
  DemoTransferCubit({this.tickInterval = const Duration(milliseconds: 150)})
    : super(const DemoTransferState());

  static const total = 65536;
  static const chunk = 8192;
  final Duration tickInterval;
  Uint8List? _source, _staging;
  List<Digest> _manifest = const [];
  Digest? _expected;
  Timer? _timer;
  int _epoch = 0;

  void start(DemoTransferDirection direction) {
    if (isClosed ||
        state.phase == DemoTransferPhase.running ||
        state.phase == DemoTransferPhase.paused) {
      return;
    }
    _clear();
    final source = Uint8List.fromList(
      List<int>.generate(total, (i) => (i * 31 + 17) & 255),
    );
    _source = source;
    _staging = Uint8List(total);
    _expected = sha256.convert(source);
    _manifest = List.unmodifiable([
      for (var offset = 0; offset < total; offset += chunk)
        sha256.convert(Uint8List.sublistView(source, offset, offset + chunk)),
    ]);
    emit(
      DemoTransferState(
        direction: direction,
        phase: DemoTransferPhase.running,
        totalBytes: total,
      ),
    );
    _schedule();
  }

  void _schedule() {
    final epoch = ++_epoch;
    _timer = Timer.periodic(tickInterval, (_) {
      if (isClosed ||
          epoch != _epoch ||
          state.phase != DemoTransferPhase.running) {
        return;
      }
      final source = _source;
      final staging = _staging;
      if (source == null || staging == null) {
        _fail();
        return;
      }
      final offset = state.verifiedBytes;
      final end = offset + chunk;
      if (end > total || offset % chunk != 0) {
        _fail();
        return;
      }
      final bytes = Uint8List.sublistView(source, offset, end);
      if (sha256.convert(bytes) != _manifest[offset ~/ chunk]) {
        _fail();
        return;
      }
      staging.setRange(offset, end, bytes);
      if (sha256.convert(Uint8List.sublistView(staging, offset, end)) !=
          _manifest[offset ~/ chunk]) {
        _fail();
        return;
      }
      if (end == total) {
        if (sha256.convert(staging) != _expected) {
          _fail();
          return;
        }
        final direction = state.direction;
        _clear();
        emit(
          DemoTransferState(
            direction: direction,
            phase: DemoTransferPhase.complete,
            verifiedBytes: total,
            totalBytes: total,
          ),
        );
      } else {
        emit(
          DemoTransferState(
            direction: state.direction,
            phase: DemoTransferPhase.running,
            verifiedBytes: end,
            totalBytes: total,
          ),
        );
      }
    });
  }

  void pause() {
    if (isClosed || state.phase != DemoTransferPhase.running) return;
    _timer?.cancel();
    _epoch++;
    emit(
      DemoTransferState(
        direction: state.direction,
        phase: DemoTransferPhase.paused,
        verifiedBytes: state.verifiedBytes,
        totalBytes: total,
      ),
    );
  }

  void resume() {
    if (isClosed ||
        state.phase != DemoTransferPhase.paused ||
        _source == null ||
        _staging == null) {
      return;
    }
    emit(
      DemoTransferState(
        direction: state.direction,
        phase: DemoTransferPhase.running,
        verifiedBytes: state.verifiedBytes,
        totalBytes: total,
      ),
    );
    _schedule();
  }

  void cancel() {
    if (isClosed ||
        !const {
          DemoTransferPhase.running,
          DemoTransferPhase.paused,
        }.contains(state.phase)) {
      return;
    }
    final direction = state.direction;
    _clear();
    emit(
      DemoTransferState(
        direction: direction,
        phase: DemoTransferPhase.cancelled,
      ),
    );
  }

  void _fail() {
    final direction = state.direction;
    _clear();
    emit(
      DemoTransferState(direction: direction, phase: DemoTransferPhase.failed),
    );
  }

  void _clear() {
    _timer?.cancel();
    _timer = null;
    _epoch++;
    _source = null;
    _staging = null;
    _manifest = const [];
    _expected = null;
  }

  @override
  Future<void> close() {
    _clear();
    return super.close();
  }
}
