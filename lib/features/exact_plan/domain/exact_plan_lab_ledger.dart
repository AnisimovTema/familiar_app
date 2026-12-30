import 'exact_plan.dart';

enum ExactPlanChoice { approve, reject }

/// A local UI selection, not an authorization proof or Core receipt.
class ExactPlanLocalChoice {
  const ExactPlanLocalChoice({
    required this.choice,
    required this.challengeId,
    required this.planDigest,
    required this.payloadDigest,
  });
  final ExactPlanChoice choice;
  final String challengeId, planDigest, payloadDigest;
}

/// In-memory review replay guard for a single demo app session. Does not
/// authenticate a human, persist a secret, sign a plan, or authorize a tool.
class ExactPlanLabLedger {
  final _pending = <String, ExactPlanReview>{};
  final _challengeForContext = <String, String>{};
  final _highestRevision = <String, int>{};
  final _terminal = <String>{};
  int _observedNow = 0;
  static const maximumContexts = 256;

  void _observe(int now) {
    if (now > _observedNow) _observedNow = now;
  }

  bool _same(ExactPlanReview a, ExactPlanReview b) =>
      a.challengeId == b.challengeId &&
      a.contextKey == b.contextKey &&
      a.planDigest == b.planDigest &&
      a.payloadDigest == b.payloadDigest &&
      a.expiresAt == b.expiresAt;

  void _check(ExactPlanReview review, int now) {
    if (now < 1 || now > exactPlanMaxTime) {
      throw const ExactPlanFailure(ExactPlanFailureKind.expired);
    }
    _observe(now);
    if (_terminal.contains(review.challengeId)) {
      throw const ExactPlanFailure(ExactPlanFailureKind.replay);
    }
    if (_observedNow >= review.expiresAt ||
        _observedNow >= review.scope.sessionExpiresAt) {
      if (_pending.containsKey(review.challengeId) ||
          _terminal.length < maximumContexts) {
        _terminal.add(review.challengeId);
      }
      throw const ExactPlanFailure(ExactPlanFailureKind.expired);
    }
    if (review.expiresAt - _observedNow > 90) {
      throw const ExactPlanFailure(ExactPlanFailureKind.scope);
    }
    final highest = _highestRevision[review.plan.planId] ?? 0;
    if (review.plan.revision < highest) {
      throw const ExactPlanFailure(ExactPlanFailureKind.stale);
    }
  }

  void register(ExactPlanReview review, {required int nowUnix}) {
    _check(review, nowUnix);
    final existing = _pending[review.challengeId];
    if (existing != null && !_same(existing, review)) {
      throw const ExactPlanFailure(ExactPlanFailureKind.mismatch);
    }
    final challenge = _challengeForContext[review.contextKey];
    if (challenge != null && challenge != review.challengeId) {
      throw const ExactPlanFailure(ExactPlanFailureKind.mismatch);
    }
    if (existing == null && _pending.length >= maximumContexts) {
      throw const ExactPlanFailure(ExactPlanFailureKind.unavailable);
    }
    _pending[review.challengeId] = review;
    _challengeForContext[review.contextKey] = review.challengeId;
    _highestRevision[review.plan.planId] = review.plan.revision;
  }

  ExactPlanLocalChoice select(
    ExactPlanReview review, {
    required ExactPlanChoice choice,
    required String displayedChallengeId,
    required String displayedPlanDigest,
    required String displayedPayloadDigest,
    required int nowUnix,
  }) {
    _check(review, nowUnix);
    final existing = _pending[review.challengeId];
    if (existing == null || !_same(existing, review)) {
      throw const ExactPlanFailure(ExactPlanFailureKind.mismatch);
    }
    if (displayedChallengeId != review.challengeId ||
        displayedPlanDigest != review.planDigest ||
        displayedPayloadDigest != review.payloadDigest) {
      // A changed visible review can never be silently retried.
      _terminal.add(review.challengeId);
      throw const ExactPlanFailure(ExactPlanFailureKind.mismatch);
    }
    _terminal.add(review.challengeId);
    return ExactPlanLocalChoice(
      choice: choice,
      challengeId: review.challengeId,
      planDigest: review.planDigest,
      payloadDigest: review.payloadDigest,
    );
  }

  /// Called when monotonic route timer fires or review leaves screen. An
  /// observed expiry/abandoned challenge cannot be reopened on wall rollback.
  void invalidate(ExactPlanReview review) {
    final existing = _pending[review.challengeId];
    if (existing != null && _same(existing, review)) {
      _terminal.add(review.challengeId);
    }
  }
}
