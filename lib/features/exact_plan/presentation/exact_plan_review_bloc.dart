import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/exact_plan.dart';
import '../domain/exact_plan_lab_ledger.dart';

enum ExactPlanReviewStatus { pending, selected, expired, failed }

class ExactPlanReviewState {
  const ExactPlanReviewState(
    this.review, {
    this.status = ExactPlanReviewStatus.pending,
    this.localChoice,
    this.failure,
  });
  final ExactPlanReview review;
  final ExactPlanReviewStatus status;
  final ExactPlanLocalChoice? localChoice;
  final ExactPlanFailureKind? failure;
  bool get canChoose => status == ExactPlanReviewStatus.pending;
}

sealed class ExactPlanReviewEvent {
  const ExactPlanReviewEvent();
}

class ExactPlanChoiceSelected extends ExactPlanReviewEvent {
  const ExactPlanChoiceSelected({
    required this.choice,
    required this.challengeId,
    required this.planDigest,
    required this.payloadDigest,
  });
  final ExactPlanChoice choice;
  final String challengeId, planDigest, payloadDigest;
}

class _Expired extends ExactPlanReviewEvent {
  const _Expired();
}

/// The only available mutation records explicit local demo selection. No
/// owner-proof callback, signing API, HTTP request or execution receipt.
class ExactPlanReviewBloc
    extends Bloc<ExactPlanReviewEvent, ExactPlanReviewState> {
  ExactPlanReviewBloc(
    ExactPlanReview review,
    this._ledger, {
    int Function()? clock,
  }) : _clock = clock ?? _systemClock,
       super(_initial(review, _ledger, clock ?? _systemClock)) {
    on<ExactPlanChoiceSelected>((event, emit) {
      if (!state.canChoose) return;
      try {
        final choice = _ledger.select(
          state.review,
          choice: event.choice,
          displayedChallengeId: event.challengeId,
          displayedPlanDigest: event.planDigest,
          displayedPayloadDigest: event.payloadDigest,
          nowUnix: _clock(),
        );
        _expiry?.cancel();
        emit(
          ExactPlanReviewState(
            state.review,
            status: ExactPlanReviewStatus.selected,
            localChoice: choice,
          ),
        );
      } on ExactPlanFailure catch (failure) {
        _expiry?.cancel();
        _ledger.invalidate(state.review);
        emit(
          ExactPlanReviewState(
            state.review,
            status: failure.kind == ExactPlanFailureKind.expired
                ? ExactPlanReviewStatus.expired
                : ExactPlanReviewStatus.failed,
            failure: failure.kind,
          ),
        );
      }
    });
    on<_Expired>((event, emit) {
      if (!state.canChoose) return;
      _ledger.invalidate(state.review);
      emit(
        ExactPlanReviewState(
          state.review,
          status: ExactPlanReviewStatus.expired,
          failure: ExactPlanFailureKind.expired,
        ),
      );
    });
    if (state.canChoose) {
      final seconds = review.expiresAt - _clock();
      _expiry = Timer(Duration(seconds: seconds.clamp(0, 90)), () {
        if (!isClosed) add(const _Expired());
      });
    }
  }

  static int _systemClock() => DateTime.now().millisecondsSinceEpoch ~/ 1000;
  static ExactPlanReviewState _initial(
    ExactPlanReview review,
    ExactPlanLabLedger ledger,
    int Function() clock,
  ) {
    try {
      ledger.register(review, nowUnix: clock());
      return ExactPlanReviewState(review);
    } on ExactPlanFailure catch (failure) {
      return ExactPlanReviewState(
        review,
        status: failure.kind == ExactPlanFailureKind.expired
            ? ExactPlanReviewStatus.expired
            : ExactPlanReviewStatus.failed,
        failure: failure.kind,
      );
    }
  }

  final ExactPlanLabLedger _ledger;
  final int Function() _clock;
  Timer? _expiry;

  @override
  Future<void> close() async {
    _expiry?.cancel();
    _ledger.invalidate(state.review);
    await super.close();
  }
}
