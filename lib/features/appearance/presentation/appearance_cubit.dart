import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/appearance_store.dart';
import '../domain/appearance_mode.dart';

export '../domain/appearance_mode.dart';

enum AppearanceStorageStatus {
  sessionOnly,
  loading,
  ready,
  saving,
  readFailed,
  writeFailed,
}

class AppearanceCubit extends Cubit<AppearanceMode> {
  AppearanceCubit({AppearanceStore? store})
    : _store = store,
      _status = ValueNotifier(
        store == null
            ? AppearanceStorageStatus.sessionOnly
            : AppearanceStorageStatus.loading,
      ),
      super(AppearanceMode.system) {
    if (_store != null) unawaited(_load());
  }

  final AppearanceStore? _store;
  final ValueNotifier<AppearanceStorageStatus> _status;
  ValueListenable<AppearanceStorageStatus> get storageStatus => _status;

  int _generation = 0;
  bool _reading = false;
  bool _writing = false;
  bool _closing = false;
  AppearanceMode? _pendingWrite;

  bool get _active => !_closing && !isClosed;

  Future<void> _load() async {
    if (!_active || _reading || _writing || _store == null) return;
    _reading = true;
    final generation = _generation;
    _status.value = AppearanceStorageStatus.loading;
    try {
      final value = await _store.read();
      if (_active && generation == _generation) {
        if (state != value) emit(value);
        _status.value = AppearanceStorageStatus.ready;
      }
    } catch (_) {
      if (_active && generation == _generation) {
        if (state != AppearanceMode.system) emit(AppearanceMode.system);
        _status.value = AppearanceStorageStatus.readFailed;
      }
    } finally {
      _reading = false;
      if (_active && _pendingWrite != null) unawaited(_drainWrites());
    }
  }

  /// Update the running UI immediately. At most one platform operation is in
  /// flight; a late initial read cannot replace an explicit newer selection.
  /// Coalesce only not-yet-started writes; never race two writes to the key.
  bool select(AppearanceMode mode) {
    if (!_active) return false;
    final status = _status.value;
    if (state == mode &&
        status != AppearanceStorageStatus.loading &&
        status != AppearanceStorageStatus.readFailed &&
        status != AppearanceStorageStatus.writeFailed) {
      return false;
    }
    _generation++;
    if (state != mode) emit(mode);
    if (_store != null) {
      _pendingWrite = mode;
      _status.value = AppearanceStorageStatus.saving;
      unawaited(_drainWrites());
    }
    return true;
  }

  void retry() {
    if (!_active) return;
    switch (_status.value) {
      case AppearanceStorageStatus.readFailed:
        unawaited(_load());
      case AppearanceStorageStatus.writeFailed:
        select(state);
      default:
        break;
    }
  }

  Future<void> _drainWrites() async {
    if (!_active || _reading || _writing || _store == null) return;
    _writing = true;
    try {
      while (_active && _pendingWrite != null) {
        final next = _pendingWrite!;
        _pendingWrite = null;
        final generation = _generation;
        try {
          await _store.write(next);
          if (_active && generation == _generation) {
            _status.value = AppearanceStorageStatus.ready;
          }
        } catch (_) {
          if (_active && generation == _generation) {
            _status.value = AppearanceStorageStatus.writeFailed;
          }
        }
      }
    } finally {
      _writing = false;
    }
  }

  @override
  Future<void> close() {
    _closing = true;
    _pendingWrite = null;
    _status.dispose();
    // An already dispatched OS request cannot be recalled. Never emit or
    // start another write after disposal; no claim of crash-safe persistence.
    return super.close();
  }
}
