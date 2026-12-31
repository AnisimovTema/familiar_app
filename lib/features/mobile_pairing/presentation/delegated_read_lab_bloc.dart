import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../mobile_scoped/domain/mobile_scoped_repository.dart';
import '../data/delegated_read_lab_port.dart';
import '../domain/mobile_pairing.dart';

/// Only a separately injected trusted synthetic port can be opened. One app
/// demo identity and foreground lifecycle, one exact approval, never re-open.
final class DelegatedReadLabAccess {
  DelegatedReadLabAccess({
    this.port = const UnavailableDelegatedReadLabPort(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;
  final DelegatedReadLabPort port;
  final DateTime Function() _clock;
  // Close the authority and transport synchronously; notify view listeners
  // asynchronously so route disposal cannot mark a locked widget tree dirty.
  final _invalidations = StreamController<void>.broadcast();
  String? _identity;
  bool _closed = false, _claimed = false;
  DelegatedReadTransport? _transport;
  StreamSubscription<void>? _subscription;
  Timer? _expiry;
  DelegatedReadReview? get review => port.review;
  Stream<void> get invalidations => _invalidations.stream;

  bool get available =>
      !_closed &&
      !_claimed &&
      _identity != null &&
      review != null &&
      review!.expiresAt > _clock().millisecondsSinceEpoch ~/ 1000;

  void observeAppSession(String? id, {required bool demo}) {
    if (_closed) return;
    if (id != null && !demo) {
      invalidate();
      return;
    }
    if (_identity == null && demo && id != null && id.isNotEmpty) {
      _identity = id;
      final approved = review;
      if (approved != null) {
        final remaining = DateTime.fromMillisecondsSinceEpoch(
          approved.expiresAt * 1000,
          isUtc: true,
        ).difference(_clock());
        if (remaining <= Duration.zero) {
          invalidate();
        } else {
          _expiry = Timer(remaining, invalidate);
        }
      }
    } else if (_identity != null && (!demo || id != _identity)) {
      invalidate();
    }
  }

  Future<DelegatedReadTransport> openApproved(DelegatedReadReview exact) async {
    if (!available || !identical(exact, review)) {
      throw const PairingFailure(PairingFailureKind.forbidden);
    }
    _claimed = true;
    final DelegatedReadTransport transport;
    try {
      transport = await port.openApproved(exact);
    } catch (_) {
      invalidate();
      rethrow;
    }
    if (_closed ||
        exact.expiresAt <= _clock().millisecondsSinceEpoch ~/ 1000 ||
        !transport.isOpen) {
      try {
        transport.close();
      } catch (_) {
        /* Keep local denial. */
      }
      invalidate();
      throw const PairingFailure(PairingFailureKind.unauthorized);
    }
    _transport = transport;
    _subscription = transport.invalidations.listen((_) => invalidate());
    return transport;
  }

  bool get active => !_closed && _transport?.isOpen == true;

  void invalidate() {
    if (_closed) return;
    _closed = true;
    _expiry?.cancel();
    _expiry = null;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    final transport = _transport;
    _transport = null;
    try {
      transport?.close();
    } catch (_) {
      /* Still invalidate the UI. */
    }
    try {
      port.invalidate();
    } catch (_) {
      // Local view stays closed even if the native boundary fails.
    } finally {
      _invalidations.add(null);
      unawaited(_invalidations.close());
    }
  }
}

enum DelegatedLabStage {
  review,
  connecting,
  connected,
  reading,
  revoking,
  closed,
}

final class DelegatedReadLabState {
  const DelegatedReadLabState(
    this.stage, {
    this.selected,
    this.history = const [],
    this.revoked = false,
    this.revokeUnconfirmed = false,
  });
  final DelegatedLabStage stage;
  final int? selected;
  final List<MobileMessage> history;
  final bool revoked, revokeUnconfirmed;
}

final class DelegatedReadLabBloc extends Cubit<DelegatedReadLabState> {
  DelegatedReadLabBloc(this.access, this.review)
    : super(const DelegatedReadLabState(DelegatedLabStage.review)) {
    _subscription = access.invalidations.listen((_) => _invalidate());
    if (!access.available || !identical(review, access.review)) _invalidate();
  }
  final DelegatedReadLabAccess access;
  final DelegatedReadReview review;
  late final StreamSubscription<void> _subscription;
  DelegatedReadTransport? _transport;
  int _epoch = 0;
  bool _revoking = false;

  void _invalidate() {
    if (isClosed || state.stage == DelegatedLabStage.closed) return;
    ++_epoch;
    _transport = null;
    // Own revoke locally invalidates before its response is returned. Keep
    // history hidden but only confirm remote revoke after successful await.
    emit(
      DelegatedReadLabState(
        DelegatedLabStage.closed,
        revokeUnconfirmed: _revoking,
      ),
    );
  }

  bool _current(int epoch) => !isClosed && _epoch == epoch && access.active;

  Future<void> approve() async {
    if (state.stage != DelegatedLabStage.review) return;
    final epoch = ++_epoch;
    emit(const DelegatedReadLabState(DelegatedLabStage.connecting));
    try {
      final transport = await access.openApproved(review);
      if (!_current(epoch)) {
        transport.close();
        if (!access.active) _invalidate();
        return;
      }
      _transport = transport;
      final session = await transport.verifySession();
      if (!_current(epoch)) {
        if (!access.active) _invalidate();
        return;
      }
      if (session.deviceId != review.deviceId ||
          session.sessionId != review.sessionId ||
          session.generation != review.generation ||
          session.expiresAt.millisecondsSinceEpoch ~/ 1000 !=
              review.expiresAt) {
        access.invalidate();
        _invalidate();
        return;
      }
      emit(const DelegatedReadLabState(DelegatedLabStage.connected));
    } catch (_) {
      access.invalidate();
      _invalidate();
    }
  }

  Future<void> read(int chatId) async {
    if (state.stage != DelegatedLabStage.connected ||
        !review.readChatIds.contains(chatId) ||
        !access.active) {
      return;
    }
    final epoch = ++_epoch;
    emit(DelegatedReadLabState(DelegatedLabStage.reading, selected: chatId));
    try {
      final page = await _transport!.loadMessages(chatId);
      if (!_current(epoch)) {
        if (!access.active) _invalidate();
        return;
      }
      if (page.chatId != chatId ||
          page.nextBefore != null ||
          page.items.any((row) => row.chatId != chatId)) {
        access.invalidate();
        _invalidate();
        return;
      }
      emit(
        DelegatedReadLabState(
          DelegatedLabStage.connected,
          selected: chatId,
          history: List.unmodifiable(page.items),
        ),
      );
    } catch (_) {
      access.invalidate();
      _invalidate();
    }
  }

  Future<void> revoke() async {
    if (state.stage != DelegatedLabStage.connected || !access.active) return;
    final transport = _transport!;
    _revoking = true;
    emit(const DelegatedReadLabState(DelegatedLabStage.revoking));
    try {
      await transport.revoke();
      if (!isClosed) {
        emit(
          const DelegatedReadLabState(DelegatedLabStage.closed, revoked: true),
        );
      }
    } catch (_) {
      if (!isClosed) {
        emit(
          const DelegatedReadLabState(
            DelegatedLabStage.closed,
            revokeUnconfirmed: true,
          ),
        );
      }
    } finally {
      _revoking = false;
      access.invalidate();
    }
  }

  void disconnect() {
    access.invalidate();
    _invalidate();
  }

  @override
  Future<void> close() async {
    disconnect();
    await _subscription.cancel();
    return super.close();
  }
}
