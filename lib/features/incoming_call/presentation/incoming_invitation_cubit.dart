import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/incoming_call_review.dart';
import '../domain/call_decision_outbox.dart';

enum InvitationViewPhase {
  disabled,
  idle,
  checking,
  invitation,
  draft,
  queued,
  recoveryRequired,
  recoveryBlocked,
  cancelled,
  noOffer,
  unavailable,
}

/// The public UI state contains no identifiers, caller claims, receipts or grants.
final class InvitationViewState {
  const InvitationViewState(this.phase, {this.choice});
  final InvitationViewPhase phase;
  final CallReviewChoice? choice;
  bool get mediaConnected => false;
}

/// Fixture injection is only for local tests until an authenticated host and
/// durable backend exist. The production/default surface mounts no service.
final class IncomingInvitationCubit extends Cubit<InvitationViewState> {
  IncomingInvitationCubit({
    IncomingCallReview? review,
    CallDecisionOutbox? outbox,
  }) : _review = review ?? IncomingCallReview(),
       _outbox = outbox ?? CallDecisionOutbox(),
       super(const InvitationViewState(InvitationViewPhase.disabled));
  final IncomingCallReview _review;
  final CallDecisionOutbox _outbox;
  bool _active = false, _busy = false, _consumed = false;
  int _epoch = 0;
  Timer? _timer;
  CallOfferReview? _offer;
  CallDecisionDraft? _draft;
  CallIntent? _staged;

  bool _allowsNew(CallOutboxPhase phase) =>
      phase == CallOutboxPhase.idle || phase == CallOutboxPhase.terminal;

  bool _fresh(int epoch) => !isClosed && _active && _epoch == epoch;

  void resume() {
    if (isClosed || _active) return;
    _active = true;
    final epoch = _epoch;
    if (_review.phase == IncomingCallReviewPhase.disabled ||
        _outbox.phase == CallOutboxPhase.disabled) {
      return;
    }
    if (!_fresh(epoch)) return;
    final outboxPhase = _outbox.phase;
    if (!_fresh(epoch)) return;
    _publish(
      _allowsNew(outboxPhase)
          ? InvitationViewPhase.idle
          : InvitationViewPhase.recoveryBlocked,
    );
    if (!_fresh(epoch)) return;
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => checkFreshness(),
    );
  }

  void suspend() {
    if (isClosed || !_active) return;
    _active = false;
    _epoch++;
    _timer?.cancel();
    _timer = null;
    _offer = null;
    _draft = null;
    _staged = null;
    _consumed = false;
    _review.invalidate();
    _outbox.revoke();
    _publish(InvitationViewPhase.disabled);
  }

  void _publish(
    InvitationViewPhase phase, {
    CallReviewChoice? choice,
    bool force = false,
  }) {
    if (isClosed) return;
    if (force || state.phase != phase || state.choice != choice) {
      emit(InvitationViewState(phase, choice: choice));
    }
  }

  void checkFreshness() {
    if (isClosed || !_active || _busy) return;
    final epoch = _epoch;
    final old = _offer;
    if (old == null) {
      if (_staged != null) _checkRecovery(epoch);
      return;
    }
    final current = _review.currentReview;
    if (!_active || epoch != _epoch || isClosed) return;
    if (!identical(old, current)) {
      _offer = null;
      _draft = null;
      _consumed = true;
      if (_staged != null) {
        _checkRecovery(epoch);
      } else {
        _publish(InvitationViewPhase.unavailable);
      }
      return;
    }
    final staged = _staged;
    final stillStaged =
        staged == null || identical(_outbox.currentIntent, staged);
    if (!_active || epoch != _epoch || isClosed) return;
    if (!stillStaged) {
      _staged = null;
      _publish(InvitationViewPhase.recoveryBlocked);
    }
  }

  void _checkRecovery(int epoch) {
    final staged = _staged;
    final allowed = staged != null && _outbox.canCancelOwnedPrepared(staged);
    if (!_fresh(epoch)) return;
    _publish(
      allowed
          ? InvitationViewPhase.recoveryRequired
          : InvitationViewPhase.recoveryBlocked,
    );
  }

  Future<void> refresh(InvitationViewState exact) async {
    final epoch = _epoch;
    if (isClosed ||
        !_active ||
        _busy ||
        !identical(exact, state) ||
        _staged != null ||
        _draft != null ||
        _review.phase == IncomingCallReviewPhase.disabled ||
        !_allowsNew(_outbox.phase)) {
      return;
    }
    if (!_fresh(epoch) || !identical(exact, state)) return;
    _busy = true;
    _offer = null;
    _consumed = false;
    _publish(InvitationViewPhase.checking);
    final ok = await _review.refresh();
    _busy = false;
    if (isClosed || !_active || epoch != _epoch) return;
    final offer = _review.currentReview;
    final idle = _allowsNew(_outbox.phase);
    final canChoose = offer != null && _review.canPrepareDecision(offer);
    if (!_fresh(epoch)) return;
    _offer = offer;
    if (ok && offer != null && idle && canChoose) {
      _publish(InvitationViewPhase.invitation);
    } else {
      final phase = _review.phase;
      if (!_fresh(epoch)) return;
      _publish(
        phase == IncomingCallReviewPhase.noOffer
            ? InvitationViewPhase.noOffer
            : InvitationViewPhase.unavailable,
      );
    }
  }

  void choose(InvitationViewState exact, CallReviewChoice choice) {
    final epoch = _epoch;
    final offer = _offer;
    if (isClosed ||
        !_active ||
        !identical(state, exact) ||
        state.phase != InvitationViewPhase.invitation ||
        _consumed ||
        offer == null ||
        !_allowsNew(_outbox.phase)) {
      return;
    }
    if (!_fresh(epoch) || !identical(state, exact)) return;
    final draft = _review.prepareDecision(offer, choice);
    if (!_active || epoch != _epoch || isClosed) return;
    if (draft == null) {
      _publish(InvitationViewPhase.unavailable);
      return;
    }
    _draft = draft;
    _publish(InvitationViewPhase.draft, choice: choice);
  }

  void cancelDraft(InvitationViewState exact) {
    if (isClosed || !_active || !identical(state, exact) || _draft == null) {
      return;
    }
    final epoch = _epoch;
    final cancelled = _review.cancelDraft(_draft!);
    if (!_active || epoch != _epoch || isClosed) return;
    _draft = null;
    _publish(
      cancelled
          ? InvitationViewPhase.invitation
          : InvitationViewPhase.unavailable,
    );
  }

  void queue(InvitationViewState exact) {
    if (isClosed ||
        !_active ||
        !identical(state, exact) ||
        _draft == null ||
        state.phase != InvitationViewPhase.draft) {
      return;
    }
    final epoch = _epoch;
    final draft = _draft!;
    _draft = null;
    _consumed = true;
    final h = _review.takeForOutbox(draft);
    final staged = h == null ? null : _outbox.stage(h);
    if (!_active || epoch != _epoch || isClosed) return;
    final fresh = identical(_review.currentReview, _offer);
    if (!_active || epoch != _epoch || isClosed) return;
    if (staged == null || !fresh) {
      if (staged != null) {
        _staged = staged;
        _checkRecovery(epoch);
      } else {
        final allows = _allowsNew(_outbox.phase);
        if (!_fresh(epoch)) return;
        _publish(
          allows
              ? InvitationViewPhase.unavailable
              : InvitationViewPhase.recoveryBlocked,
        );
      }
      return;
    }
    _staged = staged;
    _publish(InvitationViewPhase.queued, choice: draft.choice);
    // Deliberately no submit, reconcile, transport, or media API.
  }

  void cancelQueued(InvitationViewState exact) {
    if (isClosed ||
        !_active ||
        !identical(state, exact) ||
        _staged == null ||
        (state.phase != InvitationViewPhase.queued &&
            state.phase != InvitationViewPhase.recoveryRequired)) {
      return;
    }
    final epoch = _epoch;
    final staged = _staged!;
    final cancelled = _outbox.cancelOwnedPrepared(staged);
    if (!_active || epoch != _epoch || isClosed) return;
    if (cancelled) {
      _staged = null;
      _offer = null;
      _publish(InvitationViewPhase.cancelled);
    } else {
      _checkRecovery(epoch);
    }
  }

  @override
  Future<void> close() {
    suspend();
    _review.dispose();
    _outbox.dispose();
    return super.close();
  }
}
