import 'dart:math';

import 'incoming_call_review.dart';

// Internal source-only contract, not an actual Core API schema.
final class CallOutboxNamespace {
  const CallOutboxNamespace(this.device, this.installation, this.coreDigest);
  final String device, installation, coreDigest;
}

enum CallIntentStatus {
  prepared,
  uncertain,
  recordedByCore,
  rejectedByCore,
  notAppliedByCore,
  cancelledLocally,
}

final class CallIntent {
  const CallIntent({
    required this.id,
    required this.scope,
    required this.offer,
    required this.snapshotRevision,
    required this.choice,
    required this.status,
    this.receiptId,
  });
  final String id;
  final CallReviewScope scope;
  final IncomingCallOffer offer;
  final int snapshotRevision;
  final CallReviewChoice choice;
  final CallIntentStatus status;
  final String? receiptId;
  bool get unresolved =>
      status == CallIntentStatus.prepared ||
      status == CallIntentStatus.uncertain;
  CallIntent _with(CallIntentStatus next, [String? receipt]) => CallIntent(
    id: id,
    scope: scope,
    offer: offer,
    snapshotRevision: snapshotRevision,
    choice: choice,
    status: next,
    receiptId: receipt,
  );
}

final class CallOutboxLedger {
  CallOutboxLedger(this.revision, Iterable<CallIntent> entries)
    : entries = List.unmodifiable(entries);
  final int revision;
  final List<CallIntent> entries;
}

/// Trusted durable port. Real implementation must hold an exclusive fenced
/// lease through each operation, atomically CAS and commit before success,
/// distinguish missing/corrupt state from an initialized empty ledger, and
/// reclaim an owner only after it cannot dispatch. No real store provided.
abstract interface class CallOutboxStore {
  Object? acquireExclusive(CallOutboxNamespace exactNamespace);
  CallOutboxLedger? load(Object lease);
  bool compareAndSwap(
    Object lease,
    int expectedRevision,
    List<CallIntent> entries,
  );
}

final class CallSubmitGrant {
  const CallSubmitGrant(this.handoff, this.deadline);
  final CallDecisionHandoff handoff;
  final int deadline;
}

final class CallReconcileGrant {
  const CallReconcileGrant(this.intent, this.deadline);
  final CallIntent intent;
  final int deadline;
}

enum CallReceiptResolution { recorded, rejected, notApplied }

final class VerifiedCallReceipt {
  const VerifiedCallReceipt(this.intent, this.receiptId, this.resolution);
  final CallIntent intent;
  final String receiptId;
  final CallReceiptResolution resolution;
}

/// Independently authenticated host; direct caller evidence and booleans are
/// insufficient. Host must validate real user authorization, exact offer,
/// scope, current session, and authenticated server receipt. Fixture only.
abstract interface class CallOutboxAuthority {
  CallOutboxNamespace? namespace();
  CallReviewScope? currentScope();
  int monotonicNow();
  CallSubmitGrant? authorizeSubmission(CallDecisionHandoff exact);
  CallReconcileGrant? authorizeReconciliation(CallIntent exact);
  VerifiedCallReceipt? verifyReceipt(Object evidence, CallIntent exact);
}

/// Future protected transport port. No URL, credentials or provider mounted.
abstract interface class CallControlTransport {
  Future<Object> submit(CallIntent exact, CallSubmitGrant grant);
  Future<Object> readReceipt(CallIntent exact, CallReconcileGrant grant);
}

final class UnavailableCallControlTransport implements CallControlTransport {
  const UnavailableCallControlTransport();
  @override
  Future<Object> submit(CallIntent exact, CallSubmitGrant grant) async =>
      throw StateError('unavailable');
  @override
  Future<Object> readReceipt(
    CallIntent exact,
    CallReconcileGrant grant,
  ) async => throw StateError('unavailable');
}

final class UnavailableCallOutboxAuthority implements CallOutboxAuthority {
  const UnavailableCallOutboxAuthority();
  @override
  CallOutboxNamespace? namespace() => null;
  @override
  CallReviewScope? currentScope() => null;
  @override
  int monotonicNow() => throw StateError('unavailable');
  @override
  CallSubmitGrant? authorizeSubmission(CallDecisionHandoff exact) => null;
  @override
  CallReconcileGrant? authorizeReconciliation(CallIntent exact) => null;
  @override
  VerifiedCallReceipt? verifyReceipt(Object evidence, CallIntent exact) => null;
}

final class UnavailableCallOutboxStore implements CallOutboxStore {
  const UnavailableCallOutboxStore();
  @override
  Object? acquireExclusive(CallOutboxNamespace exactNamespace) => null;
  @override
  CallOutboxLedger? load(Object lease) => null;
  @override
  bool compareAndSwap(
    Object lease,
    int expectedRevision,
    List<CallIntent> entries,
  ) => false;
}

enum CallOutboxPhase {
  disabled,
  unavailable,
  idle,
  prepared,
  uncertain,
  terminal,
}

final class CallDecisionOutbox {
  CallDecisionOutbox({
    CallOutboxAuthority authority = const UnavailableCallOutboxAuthority(),
    CallOutboxStore store = const UnavailableCallOutboxStore(),
    CallControlTransport transport = const UnavailableCallControlTransport(),
    bool enabled = false,
  }) : // Public named injection is intentionally separate from private fields.
       // ignore: prefer_initializing_formals
       _authority = authority,
       // ignore: prefer_initializing_formals
       _store = store,
       // ignore: prefer_initializing_formals
       _transport = transport,
       // ignore: prefer_initializing_formals
       _enabled = enabled {
    if (!enabled) return;
    final gen = ++_generation;
    _namespace = _query<CallOutboxNamespace?>(_authority.namespace, gen);
    if (_namespace == null || !_validNamespace(_namespace!)) {
      _failStore();
      return;
    }
    _lease = _query<Object?>(() => _store.acquireExclusive(_namespace!), gen);
    if (_lease == null) {
      _failStore();
      return;
    }
    _ledger = _query<CallOutboxLedger?>(() => _store.load(_lease!), gen);
    if (_ledger == null || !_validLedger(_ledger!)) {
      _failStore();
      return;
    }
    for (final i in _ledger!.entries) {
      if (i.scope.authEpoch > _epochFloor) _epochFloor = i.scope.authEpoch;
    }
    // A restarted owner cannot prove object identity for any prior binding.
    // Conservatively retire the recovered high-water for all new submissions;
    // separately authorized exact receipt reconciliation does not use this gate.
    _retiredEpoch = _epochFloor;
  }
  final CallOutboxAuthority _authority;
  final CallOutboxStore _store;
  final CallControlTransport _transport;
  final bool _enabled;
  bool _disposed = false,
      _unavailable = false,
      _inCallback = false,
      _busy = false,
      _pendingTransport = false,
      _clockFailed = false,
      _unknownRetired = false;
  int _generation = 0, _lastNow = -1, _epochFloor = -1, _retiredEpoch = -1;
  CallOutboxNamespace? _namespace;
  Object? _lease;
  CallOutboxLedger? _ledger;
  CallReviewScope? _observedScope;
  CallDecisionHandoff? _live;
  String? _liveId;
  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  static final _nonce = RegExp(r'^[a-f0-9]{32}$');
  static final _digest = RegExp(r'^[a-f0-9]{64}$');
  CallOutboxPhase get phase {
    if (!_enabled || _disposed) return CallOutboxPhase.disabled;
    if (_unavailable || _inCallback || !_checkStore(_generation)) {
      return CallOutboxPhase.unavailable;
    }
    final active = _active;
    return active?.status == CallIntentStatus.prepared
        ? CallOutboxPhase.prepared
        : active?.status == CallIntentStatus.uncertain
        ? CallOutboxPhase.uncertain
        : (_ledger?.entries.isNotEmpty ?? false)
        ? CallOutboxPhase.terminal
        : CallOutboxPhase.idle;
  }

  CallIntent? get currentIntent =>
      _enabled &&
          !_disposed &&
          !_unavailable &&
          !_inCallback &&
          _checkStore(_generation)
      ? _active
      : null;
  List<CallIntent> get terminalHistory =>
      _enabled &&
          !_disposed &&
          !_unavailable &&
          !_inCallback &&
          _checkStore(_generation)
      ? List.unmodifiable(_ledger?.entries.where((i) => !i.unresolved) ?? [])
      : const [];
  CallIntent? get _active {
    for (final i in _ledger?.entries ?? const <CallIntent>[]) {
      if (i.unresolved) return i;
    }
    return null;
  }

  bool _valid(int gen) =>
      _enabled && !_disposed && !_unavailable && _generation == gen;
  T? _query<T>(T Function() f, int gen) {
    if (!_valid(gen) || _inCallback) return null;
    _inCallback = true;
    try {
      final result = f();
      return _valid(gen) ? result : null;
    } catch (_) {
      return null;
    } finally {
      _inCallback = false;
    }
  }

  bool _failStore() {
    _unavailable = true;
    _live = null;
    _liveId = null;
    return false;
  }

  bool _validNamespace(CallOutboxNamespace n) =>
      _id.hasMatch(n.device) &&
      _id.hasMatch(n.installation) &&
      _digest.hasMatch(n.coreDigest);
  bool _sameNamespace(CallOutboxNamespace a, CallOutboxNamespace b) =>
      a.device == b.device &&
      a.installation == b.installation &&
      a.coreDigest == b.coreDigest;
  bool _validScope(CallReviewScope s) =>
      _namespace != null &&
      s.device == _namespace!.device &&
      s.installation == _namespace!.installation &&
      s.coreDigest == _namespace!.coreDigest &&
      _id.hasMatch(s.session) &&
      s.authEpoch >= 0 &&
      s.deadline >= 0;
  bool _sameScope(CallReviewScope a, CallReviewScope b) =>
      a.device == b.device &&
      a.session == b.session &&
      a.installation == b.installation &&
      a.coreDigest == b.coreDigest &&
      a.authEpoch == b.authEpoch &&
      a.deadline == b.deadline;
  bool _sameOffer(IncomingCallOffer a, IncomingCallOffer b) =>
      a.invitationId == b.invitationId &&
      a.callId == b.callId &&
      a.version == b.version &&
      a.deadline == b.deadline;
  bool _validIntent(CallIntent i) =>
      _nonce.hasMatch(i.id) &&
      _validScope(i.scope) &&
      _id.hasMatch(i.offer.invitationId) &&
      _id.hasMatch(i.offer.callId) &&
      i.offer.version >= 0 &&
      i.offer.deadline >= 0 &&
      i.offer.deadline <= i.scope.deadline &&
      i.snapshotRevision >= 0 &&
      ((i.status == CallIntentStatus.recordedByCore ||
              i.status == CallIntentStatus.rejectedByCore ||
              i.status == CallIntentStatus.notAppliedByCore)
          ? i.receiptId != null && _id.hasMatch(i.receiptId!)
          : i.receiptId == null);
  (String, int) _dedup(CallIntent i) => (i.offer.invitationId, i.offer.version);
  bool _validLedger(CallOutboxLedger l) {
    if (l.revision < 0 || l.entries.length > 128) return false;
    final ids = <String>{}, offers = <(String, int)>{}, receipts = <String>{};
    final history = <String, (String, int)>{};
    int active = 0;
    for (final i in l.entries) {
      if (!_validIntent(i) || !ids.add(i.id) || !offers.add(_dedup(i))) {
        return false;
      }
      if (i.receiptId != null && !receipts.add(i.receiptId!)) return false;
      final old = history[i.offer.invitationId];
      if (old != null &&
          (i.offer.callId != old.$1 || i.offer.version <= old.$2)) {
        return false;
      }
      history[i.offer.invitationId] = (i.offer.callId, i.offer.version);
      if (i.unresolved) active++;
    }
    return active <= 1;
  }

  bool _sameIntent(CallIntent a, CallIntent b) =>
      a.id == b.id &&
      _sameScope(a.scope, b.scope) &&
      _sameOffer(a.offer, b.offer) &&
      a.snapshotRevision == b.snapshotRevision &&
      a.choice == b.choice &&
      a.status == b.status &&
      a.receiptId == b.receiptId;
  bool _sameEntries(List<CallIntent> a, List<CallIntent> b) =>
      a.length == b.length &&
      Iterable<int>.generate(a.length).every((i) => _sameIntent(a[i], b[i]));
  bool _checkStore(int gen) {
    final n = _query<CallOutboxNamespace?>(_authority.namespace, gen),
        pinned = _namespace,
        lease = _lease,
        expected = _ledger;
    if (n == null ||
        pinned == null ||
        lease == null ||
        expected == null ||
        !_sameNamespace(n, pinned)) {
      return _failStore();
    }
    final got = _query<CallOutboxLedger?>(() => _store.load(lease), gen);
    if (got == null ||
        !_validLedger(got) ||
        got.revision != expected.revision ||
        !_sameEntries(got.entries, expected.entries)) {
      return _failStore();
    }
    return _valid(gen);
  }

  bool _commit(
    int gen,
    List<CallIntent> entries, {
    bool Function()? admission,
  }) {
    final proposed = List<CallIntent>.unmodifiable(entries);
    if (!_checkStore(gen) ||
        !_validLedger(CallOutboxLedger(_ledger!.revision + 1, proposed))) {
      return _failStore();
    }
    // Receipt acceptance may have a shorter authorization than the durable
    // operation. Recheck after the store/namespace callbacks, immediately
    // before entering the trusted atomic CAS. False leaves uncertainty intact.
    if (admission != null && !admission()) return false;
    if (!_valid(gen)) return false;
    final expected = _ledger!, lease = _lease!;
    final ok = _query(
      () => _store.compareAndSwap(lease, expected.revision, proposed),
      gen,
    );
    if (ok != true) return _failStore();
    final got = _query<CallOutboxLedger?>(() => _store.load(lease), gen);
    if (got == null ||
        !_validLedger(got) ||
        got.revision != expected.revision + 1 ||
        !_sameEntries(got.entries, proposed)) {
      return _failStore();
    }
    _ledger = got;
    return _valid(gen);
  }

  bool _replace(
    int gen,
    CallIntent exact,
    CallIntent next, {
    bool Function()? admission,
  }) {
    if (!identical(exact, _active)) return false;
    return _commit(gen, [
      for (final i in _ledger!.entries) identical(i, exact) ? next : i,
    ], admission: admission);
  }

  int? _now(int gen) {
    if (_clockFailed) return null;
    final n = _query(_authority.monotonicNow, gen);
    if (n == null) return null;
    if (n < 0 || n < _lastNow) {
      _clockFailed = true;
      return null;
    }
    _lastNow = n;
    return n;
  }

  void _retireScope() {
    if (_epochFloor < 0) {
      _unknownRetired = true;
    } else if (_epochFloor > _retiredEpoch) {
      _retiredEpoch = _epochFloor;
    }
    _live = null;
    _liveId = null;
  }

  CallReviewScope? _observeScope(int gen) {
    if (!_valid(gen) || _inCallback) return null;
    _inCallback = true;
    CallReviewScope? s;
    try {
      s = _authority.currentScope();
    } catch (_) {
      _retireScope();
      return null;
    } finally {
      _inCallback = false;
    }
    if (s == null || !_validScope(s)) {
      _retireScope();
      return null;
    }
    if (s.authEpoch < _epochFloor ||
        (_observedScope != null &&
            s.authEpoch == _epochFloor &&
            !identical(s, _observedScope))) {
      _retireScope();
      return null;
    }
    if (s.authEpoch > _epochFloor) {
      if (_epochFloor >= 0) _retireScope();
      _epochFloor = s.authEpoch;
      _observedScope = s;
    } else {
      _observedScope ??= s;
    }
    if (_unknownRetired || !_valid(gen)) {
      _unknownRetired = false;
      _retireScope();
      return null;
    }
    return s.authEpoch <= _retiredEpoch ? null : s;
  }

  CallSubmitGrant? _freshSubmit(CallDecisionHandoff h, int gen) {
    final r = h.draft.review, s = r.scope, first = _now(gen);
    if (first == null ||
        _query(() => h.isCurrent, gen) != true ||
        first >= s.deadline ||
        first >= r.offer.deadline ||
        !identical(_observeScope(gen), s) ||
        !_checkStore(gen)) {
      return null;
    }
    final grant = _query<CallSubmitGrant?>(
      () => _authority.authorizeSubmission(h),
      gen,
    );
    final now = _now(gen);
    if (grant == null ||
        now == null ||
        !identical(grant.handoff, h) ||
        grant.deadline <= now ||
        grant.deadline > s.deadline ||
        grant.deadline > r.offer.deadline ||
        !identical(_observeScope(gen), s) ||
        !_checkStore(gen)) {
      return null;
    }
    if (_query(() => h.isCurrent, gen) != true ||
        !identical(_observeScope(gen), s) ||
        !_checkStore(gen)) {
      return null;
    }
    // All review, scope, namespace and store callbacks precede this final
    // monotonic check. In particular the review callback may advance time.
    // The injected real transport must still perform its own atomic admission.
    final last = _now(gen);
    return last != null &&
            _valid(gen) &&
            identical(grant.handoff, h) &&
            last < grant.deadline &&
            last < s.deadline &&
            last < r.offer.deadline
        ? grant
        : null;
  }

  CallReconcileGrant? _freshReconcile(CallIntent i, int gen) {
    if (_now(gen) == null || !_checkStore(gen)) return null;
    final grant = _query<CallReconcileGrant?>(
      () => _authority.authorizeReconciliation(i),
      gen,
    );
    final now = _now(gen);
    if (grant == null ||
        now == null ||
        !identical(grant.intent, i) ||
        grant.deadline <= now ||
        !_checkStore(gen)) {
      return null;
    }
    final last = _now(gen);
    return last != null &&
            _valid(gen) &&
            identical(grant.intent, i) &&
            last < grant.deadline
        ? grant
        : null;
  }

  bool get _blocked =>
      !_enabled ||
      _disposed ||
      _unavailable ||
      _busy ||
      _pendingTransport ||
      _inCallback;
  String _newId() {
    final r = Random.secure();
    return List.generate(
      16,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  /// Explicitly persist a local intent only; no submission occurs here.
  CallIntent? stage(CallDecisionHandoff h) {
    if (_blocked || _active != null) return null;
    final gen = ++_generation;
    if (_freshSubmit(h, gen) == null) return null;
    final r = h.draft.review;
    final entries = _ledger!.entries;
    if (entries.length >= 128 ||
        entries.any(
          (i) =>
              i.offer.invitationId == r.offer.invitationId &&
              (i.offer.callId != r.offer.callId ||
                  i.offer.version >= r.offer.version),
        )) {
      return null;
    }
    final CallIntent next;
    try {
      next = CallIntent(
        id: _newId(),
        scope: r.scope,
        offer: r.offer,
        snapshotRevision: r.snapshotRevision,
        choice: h.draft.choice,
        status: CallIntentStatus.prepared,
      );
    } catch (_) {
      return null;
    }
    if (!_validIntent(next) || !_commit(gen, [...entries, next])) return null;
    if (_freshSubmit(h, gen) == null) return null;
    _live = h;
    _liveId = next.id;
    return _active;
  }

  Future<Object>? _startTransport(Future<Object> Function() action, int gen) {
    if (!_valid(gen) || _inCallback) return null;
    _inCallback = true;
    try {
      final future = action();
      _pendingTransport = true;
      future.then<void>(
        (_) {
          _pendingTransport = false;
        },
        onError: (Object _, StackTrace _) {
          _pendingTransport = false;
        },
      );
      return future;
    } catch (_) {
      return null;
    } finally {
      _inCallback = false;
    }
  }

  bool _recordReceipt(
    CallIntent exact,
    Object evidence,
    int gen, {
    CallDecisionHandoff? live,
  }) {
    // For submit return, scope must still be fresh; old-scope evidence may be
    // reconciled later only by explicitly authorized read-only receipt path.
    if (!_valid(gen) ||
        !identical(exact, _active) ||
        exact.status != CallIntentStatus.uncertain ||
        _now(gen) == null ||
        !_checkStore(gen)) {
      return false;
    }
    final verified = _query<VerifiedCallReceipt?>(
      () => _authority.verifyReceipt(evidence, exact),
      gen,
    );
    if (verified == null ||
        !identical(verified.intent, exact) ||
        !_id.hasMatch(verified.receiptId) ||
        !_valid(gen) ||
        _now(gen) == null ||
        !_checkStore(gen)) {
      return false;
    }
    final int deadline;
    if (live != null) {
      final grant = _freshSubmit(live, gen);
      if (grant == null) return false;
      deadline = grant.deadline;
    } else {
      final grant = _freshReconcile(exact, gen);
      if (grant == null) return false;
      deadline = grant.deadline;
    }
    bool admission() {
      if (!identical(exact, _active) || !_valid(gen)) return false;
      final int? renewed = live != null
          ? _freshSubmit(live, gen)?.deadline
          : _freshReconcile(exact, gen)?.deadline;
      final last = _now(gen);
      return renewed != null &&
          last != null &&
          _valid(gen) &&
          last < deadline &&
          last < renewed;
    }

    final status = switch (verified.resolution) {
      CallReceiptResolution.recorded => CallIntentStatus.recordedByCore,
      CallReceiptResolution.rejected => CallIntentStatus.rejectedByCore,
      CallReceiptResolution.notApplied => CallIntentStatus.notAppliedByCore,
    };
    return _replace(
      gen,
      exact,
      exact._with(status, verified.receiptId),
      admission: admission,
    );
  }

  /// Explicit one-shot submission. Uncertain is committed/read back BEFORE
  /// transport dispatch. No timeout or ambiguous result permits resubmission.
  Future<bool> submit(CallIntent exact) async {
    if (_blocked ||
        !identical(exact, _active) ||
        exact.status != CallIntentStatus.prepared ||
        _live == null ||
        _liveId != exact.id) {
      return false;
    }
    final gen = ++_generation, h = _live!;
    _busy = true;
    try {
      if (_freshSubmit(h, gen) == null) return false;
      if (!_replace(gen, exact, exact._with(CallIntentStatus.uncertain))) {
        return false;
      }
      // Once uncertain exists, never submit this ID again, even if dispatch is not reached.
      _live = null;
      _liveId = null;
      final uncertain = _active!, grant = _freshSubmit(h, gen);
      if (grant == null) return false;
      final future = _startTransport(
        () => _transport.submit(uncertain, grant),
        gen,
      );
      if (future == null) return false;
      final evidence = await future.timeout(const Duration(seconds: 15));
      return _recordReceipt(uncertain, evidence, gen, live: h);
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }

  /// Explicit read-only reconciliation, including old logged-out/expired
  /// scope only when independently authorized. Never retries the submission.
  Future<bool> reconcile(CallIntent exact) async {
    if (_blocked ||
        !identical(exact, _active) ||
        exact.status != CallIntentStatus.uncertain) {
      return false;
    }
    final gen = ++_generation;
    _busy = true;
    try {
      final grant = _freshReconcile(exact, gen);
      if (grant == null) return false;
      final future = _startTransport(
        () => _transport.readReceipt(exact, grant),
        gen,
      );
      if (future == null) return false;
      final evidence = await future.timeout(const Duration(seconds: 15));
      return _recordReceipt(exact, evidence, gen);
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }

  /// UI recovery for a prepared *never submitted* record, even if its offer
  /// expired. Exact still-authorized scope required; old/replaced/expired
  /// scope and uncertain records cannot be discarded by this operation.
  CallReviewScope? _livePreparedScope(CallIntent exact) {
    final live = _live;
    if (live == null ||
        _liveId != exact.id ||
        !_sameScope(live.draft.review.scope, exact.scope)) {
      return null;
    }
    return live.draft.review.scope;
  }

  bool _ownedPreparedScope(CallIntent exact, CallReviewScope scope, int gen) {
    if (!_valid(gen) ||
        !identical(exact, _active) ||
        exact.status != CallIntentStatus.prepared ||
        !_sameScope(scope, exact.scope)) {
      return false;
    }
    final first = _now(gen);
    if (first == null ||
        first >= scope.deadline ||
        !identical(_observeScope(gen), scope)) {
      return false;
    }
    final last = _now(gen);
    return last != null &&
        last < scope.deadline &&
        _valid(gen) &&
        identical(exact, _active);
  }

  bool canCancelOwnedPrepared(CallIntent exact) {
    if (_blocked) return false;
    final scope = _livePreparedScope(exact);
    if (scope == null) return false;
    final gen = _generation;
    return _checkStore(gen) && _ownedPreparedScope(exact, scope, gen);
  }

  bool cancelOwnedPrepared(CallIntent exact) {
    final scope = _livePreparedScope(exact);
    if (scope == null || !canCancelOwnedPrepared(exact)) return false;
    final gen = ++_generation;
    _live = null;
    _liveId = null;
    // Recheck exact live scope (not the deserialized scope copy) after storage
    // callbacks immediately before CAS. Restarted owners have no live proof.
    return _replace(
      gen,
      exact,
      exact._with(CallIntentStatus.cancelledLocally),
      admission: () => _ownedPreparedScope(exact, scope, gen),
    );
  }

  /// Prepared only. No transport has been dispatched for this durable state.
  /// An uncertain record is never locally cleared or marked cancelled.
  bool cancelPrepared(CallIntent exact) {
    if (_blocked ||
        !identical(exact, _active) ||
        exact.status != CallIntentStatus.prepared) {
      return false;
    }
    final gen = ++_generation;
    _live = null;
    _liveId = null;
    return _replace(gen, exact, exact._with(CallIntentStatus.cancelledLocally));
  }

  void revoke() {
    _generation++;
    _retireScope();
  }

  void dispose() {
    revoke();
    _disposed = true;
  }
}
