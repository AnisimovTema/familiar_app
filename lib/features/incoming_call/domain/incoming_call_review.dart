import 'dart:convert';

/// Private client contract, not a Core wire schema or proof of authorization.
/// The trusted host must authenticate every scope and reproduce its exact
/// identity until the next authorization epoch. Deadlines are local monotonic.
final class CallReviewScope {
  const CallReviewScope({
    required this.device,
    required this.session,
    required this.installation,
    required this.coreDigest,
    required this.authEpoch,
    required this.deadline,
  });
  final String device, session, installation, coreDigest;
  final int authEpoch, deadline;
}

final class IncomingCallOffer {
  const IncomingCallOffer({
    required this.invitationId,
    required this.callId,
    required this.version,
    required this.deadline,
  });
  final String invitationId, callId;
  final int version, deadline;
}

final class VerifiedCallSnapshot {
  const VerifiedCallSnapshot({
    required this.scope,
    required this.revision,
    required this.offer,
  });
  final CallReviewScope scope;
  final int revision;
  final IncomingCallOffer? offer;
}

abstract interface class IncomingCallReviewAuthority {
  CallReviewScope? currentScope();
  int monotonicNow();

  /// Read-only protected snapshot. Never uses the generic push as authority.
  Future<Object> readSnapshot(CallReviewScope exactScope);

  /// Verifies authenticated evidence and maps server time to local monotonic
  /// deadlines. A parsed object or caller boolean alone is not proof.
  VerifiedCallSnapshot? verifySnapshot(
    Object evidence,
    CallReviewScope exactScope,
  );
}

final class UnavailableIncomingCallReviewAuthority
    implements IncomingCallReviewAuthority {
  const UnavailableIncomingCallReviewAuthority();
  @override
  CallReviewScope? currentScope() => null;
  @override
  int monotonicNow() => throw StateError('unavailable');
  @override
  Future<Object> readSnapshot(CallReviewScope exactScope) async =>
      throw StateError('unavailable');
  @override
  VerifiedCallSnapshot? verifySnapshot(
    Object evidence,
    CallReviewScope exactScope,
  ) => null;
}

enum IncomingCallReviewPhase {
  disabled,
  idle,
  loading,
  offerAvailable,
  draftPrepared,
  noOffer,
  unavailable,
}

enum CallReviewChoice { accept, decline }

/// Local review handle; not an authenticated acceptance or connected call.
final class CallOfferReview {
  CallOfferReview._(this.scope, this.snapshotRevision, this.offer);
  final CallReviewScope scope;
  final int snapshotRevision;
  final IncomingCallOffer offer;
}

/// Local explicit user review only, no transport, expiry extension or send.
final class CallDecisionDraft {
  CallDecisionDraft._(this.review, this.choice);
  final CallOfferReview review;
  final CallReviewChoice choice;
}

/// Minted only by the explicit one-shot review handoff, not by a caller or
/// generic attention hint. A protected outbox still needs independent authority.
final class CallDecisionHandoff {
  CallDecisionHandoff._(this.draft, this._current);
  final CallDecisionDraft draft;
  final bool Function() _current;

  /// Local review freshness only, never authenticated transport authority.
  bool get isCurrent => _current();
}

const _genericAttention =
    '{"aps":{"alert":{"title":"Ассистесса","body":"Откройте Familiar"}},"event":"attention_available"}';

final class IncomingCallReview {
  IncomingCallReview({
    IncomingCallReviewAuthority authority =
        const UnavailableIncomingCallReviewAuthority(),
    bool enabled = false,
  }) : // Keep public named inputs and private fields separate.
       // ignore: prefer_initializing_formals
       _authority = authority,
       // ignore: prefer_initializing_formals
       _enabled = enabled;
  final IncomingCallReviewAuthority _authority;
  final bool _enabled;
  bool _disposed = false,
      _busy = false,
      _readPending = false,
      _inAuthority = false,
      _clockFailed = false,
      _attention = false;
  int _generation = 0, _lastNow = -1;
  CallReviewScope? _scope, _observedScope;
  int _observedEpoch = -1, _retiredEpoch = -1;
  bool _unknownInvalidation = false;
  VerifiedCallSnapshot? _lastSnapshot;
  CallOfferReview? _review;
  CallDecisionDraft? _draft;
  final Set<(String, String, int)> _consumed = {};
  final Map<String, IncomingCallOffer> _offerHistory = {};
  IncomingCallReviewPhase _phase = IncomingCallReviewPhase.idle;

  /// No push delivery/read receipt, and no offer identity from a generic hint.
  bool get attentionPending => _enabled && !_disposed && _attention;
  IncomingCallReviewPhase get phase {
    if (!_enabled || _disposed) return IncomingCallReviewPhase.disabled;
    if (_review != null) _checkVisible();
    return _phase;
  }

  CallOfferReview? get currentReview => _checkVisible() ? _review : null;
  CallDecisionDraft? get currentDraft => _checkVisible() ? _draft : null;
  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  static final _digest = RegExp(r'^[a-f0-9]{64}$');
  bool _validScope(CallReviewScope s) =>
      _id.hasMatch(s.device) &&
      _id.hasMatch(s.session) &&
      _id.hasMatch(s.installation) &&
      _digest.hasMatch(s.coreDigest) &&
      s.authEpoch >= 0 &&
      s.deadline >= 0;
  bool _validOffer(IncomingCallOffer o, CallReviewScope s, int now) =>
      _id.hasMatch(o.invitationId) &&
      _id.hasMatch(o.callId) &&
      o.version >= 0 &&
      o.deadline <= s.deadline &&
      o.deadline > now;
  bool _sameOffer(IncomingCallOffer? a, IncomingCallOffer? b) =>
      a == null || b == null
      ? a == null && b == null
      : a.invitationId == b.invitationId &&
            a.callId == b.callId &&
            a.version == b.version &&
            a.deadline == b.deadline;
  bool _sameSnapshot(VerifiedCallSnapshot a, VerifiedCallSnapshot b) =>
      identical(a.scope, b.scope) &&
      a.revision == b.revision &&
      _sameOffer(a.offer, b.offer);
  bool _validGeneration(int gen) =>
      _enabled && !_disposed && _generation == gen;
  T? _query<T>(T Function() f, int gen) {
    if (!_validGeneration(gen) || _inAuthority) return null;
    _inAuthority = true;
    try {
      final result = f();
      return _validGeneration(gen) ? result : null;
    } catch (_) {
      return null;
    } finally {
      _inAuthority = false;
    }
  }

  int? _now(int gen) {
    if (_clockFailed) return null;
    final now = _query(_authority.monotonicNow, gen);
    if (now == null) return null;
    if (now < 0 || now < _lastNow) {
      _clockFailed = true;
      return null;
    }
    _lastNow = now;
    return now;
  }

  void _retireObserved() {
    if (_observedEpoch < 0) {
      _unknownInvalidation = true;
    } else if (_observedEpoch > _retiredEpoch) {
      _retiredEpoch = _observedEpoch;
    }
  }

  /// Record every trusted observation, even if an authority callback reenters
  /// invalidate before the first scope is admitted. Never revive an epoch
  /// after an observed replacement, disappearance, collision or rollback.
  CallReviewScope? _observeCurrent(int gen) {
    if (!_validGeneration(gen) || _inAuthority) return null;
    _inAuthority = true;
    CallReviewScope? observed;
    try {
      observed = _authority.currentScope();
    } catch (_) {
      if (_observedScope != null) _retireObserved();
      return null;
    } finally {
      _inAuthority = false;
    }
    if (observed == null || !_validScope(observed)) {
      if (_observedScope != null) _retireObserved();
      return null;
    }
    if (observed.authEpoch < _observedEpoch ||
        (observed.authEpoch == _observedEpoch &&
            !identical(observed, _observedScope))) {
      _retireObserved();
      return null;
    }
    if (observed.authEpoch > _observedEpoch) {
      if (_observedEpoch >= 0) _retireObserved();
      _observedEpoch = observed.authEpoch;
      _observedScope = observed;
    }
    if (_unknownInvalidation || !_validGeneration(gen)) {
      // An unknown first invalidation cannot establish a trusted old epoch.
      // Conservatively retire this first observed binding; the host must rotate.
      _unknownInvalidation = false;
      _retireObserved();
      return null;
    }
    if (observed.authEpoch <= _retiredEpoch) return null;
    return observed;
  }

  int? _fresh(CallReviewScope s, int gen) {
    if (!_validGeneration(gen) ||
        !_validScope(s) ||
        s.authEpoch <= _retiredEpoch) {
      return null;
    }
    final first = _now(gen);
    if (first == null ||
        first >= s.deadline ||
        !identical(_observeCurrent(gen), s)) {
      return null;
    }
    final last = _now(gen);
    return last == null || last >= s.deadline || s.authEpoch <= _retiredEpoch
        ? null
        : last;
  }

  void _clear(IncomingCallReviewPhase next) {
    _review = null;
    _draft = null;
    _phase = next;
  }

  void _failed(int gen) {
    if (_validGeneration(gen)) _clear(IncomingCallReviewPhase.unavailable);
  }

  bool _checkVisible() {
    final r = _review;
    if (r == null || !_enabled || _disposed) return false;
    final gen = _generation, now = _fresh(r.scope, _generation);
    if (!_validGeneration(gen)) return false;
    if (now == null || !_validOffer(r.offer, r.scope, now)) {
      _clear(IncomingCallReviewPhase.unavailable);
      return false;
    }
    return identical(r, _review);
  }

  /// A fixed generic payload can only set a local attention hint. It does not
  /// read Core, expose an invitation, ring, or invoke OS notifications.
  bool noteAttention(List<int> payload) {
    if (!_enabled || _disposed || _inAuthority) return false;
    final gen = _generation, expected = utf8.encode(_genericAttention);
    try {
      if (payload.length != expected.length || expected.length > 256) {
        return false;
      }
      for (var i = 0; i < expected.length; i++) {
        if (payload[i] != expected[i]) return false;
      }
    } catch (_) {
      return false;
    }
    if (!_validGeneration(gen)) return false;
    _attention = true;
    return true;
  }

  Future<Object>? _startRead(CallReviewScope scope, int gen) {
    if (!_validGeneration(gen) || _inAuthority) return null;
    _inAuthority = true;
    // Always return/drain an issued Future, even if a reentrant callback
    // invalidated this generation during dispatch. Late failures stay handled.
    try {
      final future = _authority.readSnapshot(scope);
      _readPending = true;
      // A local timeout cannot cancel the underlying transport. Preserve the
      // single-flight gate until its actual Future terminal, success or error.
      future.then<void>(
        (_) {
          _readPending = false;
        },
        onError: (Object _, StackTrace _) {
          _readPending = false;
        },
      );
      return future;
    } catch (_) {
      return null;
    } finally {
      _inAuthority = false;
    }
  }

  /// Explicit protected refresh only. No automatic retries or concurrent reads.
  Future<bool> refresh() async {
    if (!_enabled || _disposed || _busy || _readPending || _inAuthority) {
      return false;
    }
    final gen = ++_generation;
    _busy = true;
    _attention = false;
    _clear(IncomingCallReviewPhase.loading);
    try {
      final s = _observeCurrent(gen);
      if (s == null || _fresh(s, gen) == null) {
        _failed(gen);
        return false;
      }
      if (!identical(s, _scope)) {
        // A replaced scope must advance authenticated epoch; no same-epoch ABA.
        if (_scope != null && s.authEpoch <= _scope!.authEpoch) {
          _failed(gen);
          return false;
        }
        _scope = s;
        _lastSnapshot = null;
        _consumed.clear();
        _offerHistory.clear();
      }
      final future = _startRead(s, gen);
      if (future == null) {
        _failed(gen);
        return false;
      }
      final evidence = await future.timeout(const Duration(seconds: 15));
      if (_fresh(s, gen) == null) {
        _failed(gen);
        return false;
      }
      final verified = _query<VerifiedCallSnapshot?>(
        () => _authority.verifySnapshot(evidence, s),
        gen,
      );
      final now = _fresh(s, gen);
      if (verified == null ||
          now == null ||
          !identical(verified.scope, s) ||
          verified.revision < 0) {
        _failed(gen);
        return false;
      }
      final prior = _lastSnapshot;
      if (prior != null &&
          (verified.revision < prior.revision ||
              (verified.revision == prior.revision &&
                  !_sameSnapshot(prior, verified)))) {
        _failed(gen);
        return false;
      }
      final offer = verified.offer;
      if (offer != null) {
        if (!_validOffer(offer, s, now)) {
          _failed(gen);
          return false;
        }
        final earlier = _offerHistory[offer.invitationId];
        if (earlier != null) {
          if (offer.callId != earlier.callId ||
              offer.version < earlier.version ||
              (offer.version == earlier.version &&
                  (!_sameOffer(offer, earlier) ||
                      !_sameOffer(prior?.offer, offer)))) {
            _failed(gen);
            return false;
          }
        } else if (_offerHistory.length >= 128) {
          _failed(gen);
          return false;
        }
        _offerHistory[offer.invitationId] = offer;
      }
      _lastSnapshot = verified;
      if (offer == null) {
        _clear(IncomingCallReviewPhase.noOffer);
        return true;
      }
      _review = CallOfferReview._(s, verified.revision, offer);
      _phase = IncomingCallReviewPhase.offerAvailable;
      return true;
    } catch (_) {
      _failed(gen);
      return false;
    } finally {
      _busy = false;
    }
  }

  /// Read-only local decision eligibility for the exact currently verified
  /// invitation. No transport authority, and consumed offers stay consumed.
  bool canPrepareDecision(CallOfferReview exact) {
    if (_inAuthority ||
        !_checkVisible() ||
        !identical(exact, _review) ||
        _draft != null) {
      return false;
    }
    final key = (
      exact.offer.invitationId,
      exact.offer.callId,
      exact.offer.version,
    );
    return !_consumed.contains(key) && _consumed.length < 128;
  }

  /// Rejects stale UI handles, expired offers, and duplicate consumed choices.
  CallDecisionDraft? prepareDecision(
    CallOfferReview exact,
    CallReviewChoice choice,
  ) {
    if (!canPrepareDecision(exact)) return null;
    _draft = CallDecisionDraft._(exact, choice);
    _phase = IncomingCallReviewPhase.draftPrepared;
    return _draft;
  }

  /// Cancels an undispatched draft locally. Nothing was sent or accepted.
  bool cancelDraft(CallDecisionDraft exact) {
    if (_inAuthority || !_checkVisible() || !identical(exact, _draft)) {
      return false;
    }
    _draft = null;
    _phase = IncomingCallReviewPhase.offerAvailable;
    return true;
  }

  /// One local handoff only. The returned object is NOT a transport grant.
  /// A future authenticated durable outbox must independently revalidate the
  /// exact scope/offer, persist idempotency, and verify a Core receipt.
  CallDecisionDraft? takeDraft(CallDecisionDraft exact) {
    if (_inAuthority ||
        !_checkVisible() ||
        !identical(exact, _draft) ||
        !identical(exact.review, _review)) {
      return null;
    }
    final r = exact.review;
    if (!_consumed.add((
      r.offer.invitationId,
      r.offer.callId,
      r.offer.version,
    ))) {
      return null;
    }
    _draft = null;
    _phase = IncomingCallReviewPhase.offerAvailable;
    return exact;
  }

  /// Alternative one-shot handoff specifically for the protected outbox.
  /// Calling this consumes the same local draft as takeDraft.
  CallDecisionHandoff? takeForOutbox(CallDecisionDraft exact) {
    final taken = takeDraft(exact);
    return taken == null
        ? null
        : CallDecisionHandoff._(
            taken,
            () => _checkVisible() && identical(taken.review, _review),
          );
  }

  /// Lock/logout/background/expiry: exact current scope is retired. Host must
  /// issue fresh scope identity AND higher epoch before any later refresh.
  void invalidate() {
    _generation++;
    _retireObserved();
    _attention = false;
    _clear(IncomingCallReviewPhase.idle);
  }

  void dispose() {
    invalidate();
    _disposed = true;
  }
}
