import 'dart:async';
import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/local_notification_permission.dart';
import '../domain/incoming_notification_status.dart';

final class LocalNotificationPermissionState {
  const LocalNotificationPermissionState({
    this.permission = IncomingNotificationPermission.notChecked,
    this.busy = false,
  });
  final IncomingNotificationPermission permission;
  final bool busy;
  bool get canRequest =>
      !busy && permission == IncomingNotificationPermission.notDetermined;
}

/// One operation at a time; a stale callback cannot publish after suspend or
/// route disposal. On resume, pending completion triggers a fresh read only.
final class LocalNotificationPermissionCubit
    extends Cubit<LocalNotificationPermissionState> {
  LocalNotificationPermissionCubit(this._port)
    : super(const LocalNotificationPermissionState());
  final LocalNotificationPermission _port;
  bool _active = false, _pending = false;
  int _epoch = 0;
  String? _requestId;
  final _random = Random.secure();
  String _newId() => List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  void _cancelRequest() {
    final id = _requestId;
    _requestId = null;
    if (id != null) unawaited(_cancel(id));
  }

  Future<void> _cancel(String id) async {
    try {
      await _port.cancel(id);
    } catch (_) {}
  }

  @override
  Future<void> close() {
    _active = false;
    _epoch++;
    _cancelRequest();
    return super.close();
  }

  void resume() {
    if (isClosed || _active) return;
    _active = true;
    if (!_pending) refresh();
  }

  void suspend() {
    if (isClosed || !_active) return;
    _active = false;
    _epoch++;
    _cancelRequest();
    emit(LocalNotificationPermissionState(busy: _pending));
  }

  Future<void> refresh() => _run(false);
  Future<void> requestExplicitly() => _run(true);
  Future<void> _run(bool request) async {
    if (isClosed || !_active || _pending || (request && !state.canRequest)) {
      return;
    }
    final epoch = _epoch;
    _pending = true;
    final requestId = request ? _newId() : null;
    _requestId = requestId;
    emit(LocalNotificationPermissionState(busy: true));
    IncomingNotificationPermission value;
    try {
      value = !isClosed && _active && _epoch == epoch
          ? await (requestId != null ? _port.request(requestId) : _port.read())
          : IncomingNotificationPermission.unavailable;
    } catch (_) {
      value = IncomingNotificationPermission.unavailable;
    }
    _pending = false;
    if (_requestId == requestId) _requestId = null;
    if (isClosed) return;
    if (!_active || _epoch != epoch) {
      if (_active) {
        await refresh();
      } else {
        emit(const LocalNotificationPermissionState());
      }
      return;
    }
    emit(LocalNotificationPermissionState(permission: value));
  }
}
