import 'dart:async';

import 'package:familiar/features/incoming_call/domain/call_decision_outbox.dart';
import 'package:familiar/features/incoming_call/domain/incoming_call_review.dart';
import 'package:flutter_test/flutter_test.dart';

CallReviewScope scope([int epoch = 1, int deadline = 100]) => CallReviewScope(
  device: 'd',
  session: 's-$epoch',
  installation: 'i',
  coreDigest: 'a' * 64,
  authEpoch: epoch,
  deadline: deadline,
);
IncomingCallOffer offer([
  int version = 1,
  int deadline = 80,
  String id = 'invite',
  String call = 'call',
]) => IncomingCallOffer(
  invitationId: id,
  callId: call,
  version: version,
  deadline: deadline,
);
CallIntent copy(CallIntent i) => CallIntent(
  id: i.id,
  scope: CallReviewScope(
    device: i.scope.device,
    session: i.scope.session,
    installation: i.scope.installation,
    coreDigest: i.scope.coreDigest,
    authEpoch: i.scope.authEpoch,
    deadline: i.scope.deadline,
  ),
  offer: IncomingCallOffer(
    invitationId: i.offer.invitationId,
    callId: i.offer.callId,
    version: i.offer.version,
    deadline: i.offer.deadline,
  ),
  snapshotRevision: i.snapshotRevision,
  choice: i.choice,
  status: i.status,
  receiptId: i.receiptId,
);

class Store implements CallOutboxStore {
  Object? owner;
  CallOutboxLedger state = CallOutboxLedger(0, []);
  bool readFail = false, writeFail = false, commitThenFail = false;
  void restart() {
    owner = null;
  }

  @override
  Object? acquireExclusive(CallOutboxNamespace exactNamespace) {
    if (owner != null) return null;
    return owner = Object();
  }

  @override
  CallOutboxLedger? load(Object lease) => identical(lease, owner) && !readFail
      ? CallOutboxLedger(state.revision, state.entries.map(copy))
      : null;
  @override
  bool compareAndSwap(
    Object lease,
    int expectedRevision,
    List<CallIntent> entries,
  ) {
    if (!identical(lease, owner) ||
        expectedRevision != state.revision ||
        writeFail) {
      return false;
    }
    state = CallOutboxLedger(expectedRevision + 1, entries.map(copy));
    return !commitThenFail;
  }
}

class ReceiptEvidence {
  ReceiptEvidence(
    this.id,
    this.device,
    this.session,
    this.offerId,
    this.callId,
    this.offerVersion,
    this.snapshotRevision,
    this.choice,
    this.resolution,
    this.receiptId,
  );
  factory ReceiptEvidence.exact(
    CallIntent i, [
    CallReceiptResolution resolution = CallReceiptResolution.recorded,
    String receiptId = 'receipt',
  ]) => ReceiptEvidence(
    i.id,
    i.scope.device,
    i.scope.session,
    i.offer.invitationId,
    i.offer.callId,
    i.offer.version,
    i.snapshotRevision,
    i.choice,
    resolution,
    receiptId,
  );
  final String id, device, session, offerId, callId, receiptId;
  final int offerVersion, snapshotRevision;
  final CallReviewChoice choice;
  final CallReceiptResolution resolution;
}

class Authority implements CallOutboxAuthority, IncomingCallReviewAuthority {
  CallReviewScope? s = scope();
  int now = 1;
  int? submitDeadline, reconcileDeadline;
  void Function()? onClock;
  bool authorize = true, reconcileAllowed = true, clockFail = false;
  CallOutboxNamespace? ns = CallOutboxNamespace('d', 'i', 'a' * 64);
  Object snapshotEvidence = Object();
  VerifiedCallSnapshot? snapshot;
  ReceiptEvidence? receipt;
  void Function()? onAuthorize, onVerify, onReconcile;
  @override
  CallOutboxNamespace? namespace() => ns;
  @override
  CallReviewScope? currentScope() => s;
  @override
  int monotonicNow() {
    onClock?.call();
    if (clockFail) throw StateError('clock');
    return now;
  }

  @override
  Future<Object> readSnapshot(CallReviewScope exactScope) async =>
      snapshotEvidence;
  @override
  VerifiedCallSnapshot? verifySnapshot(Object e, CallReviewScope exactScope) =>
      identical(e, snapshotEvidence) ? snapshot : null;
  @override
  CallSubmitGrant? authorizeSubmission(CallDecisionHandoff h) {
    onAuthorize?.call();
    return authorize && identical(h.draft.review.scope, s)
        ? CallSubmitGrant(h, submitDeadline ?? h.draft.review.offer.deadline)
        : null;
  }

  @override
  CallReconcileGrant? authorizeReconciliation(CallIntent i) {
    onReconcile?.call();
    return reconcileAllowed
        ? CallReconcileGrant(i, reconcileDeadline ?? now + 10)
        : null;
  }

  @override
  VerifiedCallReceipt? verifyReceipt(Object evidence, CallIntent i) {
    onVerify?.call();
    if (!identical(evidence, receipt) || receipt == null) return null;
    final r = receipt!;
    return r.id == i.id &&
            r.device == i.scope.device &&
            r.session == i.scope.session &&
            r.offerId == i.offer.invitationId &&
            r.callId == i.offer.callId &&
            r.offerVersion == i.offer.version &&
            r.snapshotRevision == i.snapshotRevision &&
            r.choice == i.choice
        ? VerifiedCallReceipt(i, r.receiptId, r.resolution)
        : null;
  }
}

class Transport implements CallControlTransport {
  int submits = 0, reads = 0;
  CallIntent? seen;
  Object? evidence;
  Completer<Object>? pending;
  void Function(CallIntent)? onSubmit;
  bool fail = false;
  @override
  Future<Object> submit(CallIntent i, CallSubmitGrant grant) {
    submits++;
    seen = i;
    onSubmit?.call(i);
    if (fail) throw StateError('synthetic');
    return pending?.future ?? Future.value(evidence ?? Object());
  }

  @override
  Future<Object> readReceipt(CallIntent i, CallReconcileGrant grant) {
    reads++;
    seen = i;
    return pending?.future ?? Future.value(evidence ?? Object());
  }
}

Future<CallDecisionHandoff> handoff(
  Authority a, [
  IncomingCallOffer? o,
  int revision = 1,
  CallReviewChoice choice = CallReviewChoice.accept,
]) async {
  a.snapshot = VerifiedCallSnapshot(
    scope: a.s!,
    revision: revision,
    offer: o ?? offer(),
  );
  final c = IncomingCallReview(authority: a, enabled: true);
  expect(await c.refresh(), true);
  final d = c.prepareDecision(c.currentReview!, choice)!;
  final result = c.takeForOutbox(d)!;
  expect(c.takeDraft(d), isNull);
  expect(c.takeForOutbox(d), isNull);
  return result;
}

CallDecisionOutbox outbox(Authority a, Store s, Transport t) =>
    CallDecisionOutbox(authority: a, store: s, transport: t, enabled: true);
void main() {
  test(
    'default disabled and unconsumed local draft cannot mint repeated handoff',
    () async {
      final a = Authority(), s = Store(), t = Transport();
      final h = await handoff(a);
      final off = CallDecisionOutbox(authority: a, store: s, transport: t);
      expect(off.phase, CallOutboxPhase.disabled);
      expect(off.stage(h), isNull);
      expect(s.owner, isNull);
      expect(t.submits, 0);
      final unavailable = CallDecisionOutbox(enabled: true);
      expect(unavailable.phase, CallOutboxPhase.unavailable);
      expect(unavailable.stage(h), isNull);
    },
  );
  test('durable prepare and uncertain before fixture dispatch; verified exact receipt only', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    final h = await handoff(a);
    final i = b.stage(h)!;
    expect(s.state.entries.single.status, CallIntentStatus.prepared);
    expect(t.submits, 0);
    expect(b.stage(h), isNull);
    t.onSubmit = (sent) {
      expect(s.state.entries.single.status, CallIntentStatus.uncertain);
      expect(sent.id, i.id);
      expect(sent.choice, CallReviewChoice.accept);
      a.receipt = ReceiptEvidence.exact(sent);
      t.evidence = a.receipt;
    };
    expect(await b.submit(i), true);
    expect(b.phase, CallOutboxPhase.terminal);
    expect(b.terminalHistory.single.status, CallIntentStatus.recordedByCore);
    expect(b.terminalHistory.single.receiptId, 'receipt');
    expect(await b.submit(i), false);
    expect(t.submits, 1);
    expect(b.stage(h), isNull);
  });
  test('unverified response stays uncertain; wrong receipt and cancellation cannot clear', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    final i = b.stage(await handoff(a))!;
    expect(await b.submit(i), false);
    final u = b.currentIntent!;
    expect(u.status, CallIntentStatus.uncertain);
    expect(b.cancelPrepared(u), false);
    expect(await b.submit(u), false);
    a.receipt = ReceiptEvidence(
      'wrong',
      u.scope.device,
      u.scope.session,
      u.offer.invitationId,
      u.offer.callId,
      u.offer.version,
      u.snapshotRevision,
      u.choice,
      CallReceiptResolution.recorded,
      'r',
    );
    t.evidence = a.receipt;
    expect(await b.reconcile(u), false);
    a.receipt = ReceiptEvidence.exact(
      u,
      CallReceiptResolution.notApplied,
      'r2',
    );
    t.evidence = Object();
    expect(await b.reconcile(u), false);
    t.evidence = a.receipt;
    expect(await b.reconcile(u), true);
    expect(b.terminalHistory.single.status, CallIntentStatus.notAppliedByCore);
    expect(t.submits, 1);
    expect(t.reads, 3);
  });
  test('restart prepared never submits without live handoff; old lease fenced, cancel local', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    final h = await handoff(a);
    final i = b.stage(h)!;
    s.restart();
    final recovered = outbox(a, s, t);
    final p = recovered.currentIntent!;
    expect(p.id, i.id);
    expect(p, same(p));
    expect(identical(p, i), false);
    expect(await recovered.submit(p), false);
    expect(await b.submit(i), false);
    expect(t.submits, 0);
    expect(recovered.cancelPrepared(p), true);
    expect(
      recovered.terminalHistory.single.status,
      CallIntentStatus.cancelledLocally,
    );
    expect(recovered.stage(h), isNull);
  });
  test('lost acknowledgement restart uncertain exact old receipt, stable dedup across epoch', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    final i = b.stage(await handoff(a, offer(), 1, CallReviewChoice.decline))!;
    t.fail = true;
    expect(await b.submit(i), false);
    expect(t.submits, 1);
    s.restart();
    a.s = null;
    final recovered = outbox(a, s, t);
    final u = recovered.currentIntent!;
    expect(u.id, i.id);
    expect(await recovered.submit(u), false);
    a.reconcileAllowed = false;
    expect(await recovered.reconcile(u), false);
    expect(t.reads, 0);
    a.reconcileAllowed = true;
    a.receipt = ReceiptEvidence.exact(
      u,
      CallReceiptResolution.recorded,
      'old-receipt',
    );
    t.evidence = a.receipt;
    expect(await recovered.reconcile(u), true);
    expect(recovered.terminalHistory.single.choice, CallReviewChoice.decline);
    a.s = scope(2);
    expect(recovered.stage(await handoff(a)), isNull);
    expect(recovered.stage(await handoff(a, offer(2))), isNotNull);
    expect(t.submits, 1);
  });
  test(
    'write failure or ambiguous commit prevents premature fixture dispatch',
    () async {
      final a = Authority(), s = Store(), t = Transport();
      final b = outbox(a, s, t);
      final i = b.stage(await handoff(a))!;
      s.writeFail = true;
      expect(await b.submit(i), false);
      expect(b.phase, CallOutboxPhase.unavailable);
      expect(s.state.entries.single.status, CallIntentStatus.prepared);
      expect(t.submits, 0);
      s.restart();
      s.writeFail = false;
      final recovered = outbox(a, s, t);
      expect(recovered.cancelPrepared(recovered.currentIntent!), true);
      final other = Store(), b2 = outbox(a, other, t);
      final i2 = b2.stage(await handoff(a, offer(1, 80, 'other')))!;
      other.commitThenFail = true;
      expect(await b2.submit(i2), false);
      expect(other.state.entries.single.status, CallIntentStatus.uncertain);
      expect(t.submits, 0);
      other.restart();
      other.commitThenFail = false;
      final r = outbox(a, other, t);
      expect(r.currentIntent!.id, i2.id);
      expect(await r.submit(r.currentIntent!), false);
    },
  );
  test('exclusive ownership, unavailable read, corrupt ledger and namespace mismatch', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    expect(outbox(a, s, t).phase, CallOutboxPhase.unavailable);
    final h = await handoff(a);
    final i = b.stage(h)!;
    a.ns = CallOutboxNamespace('other', 'i', 'a' * 64);
    expect(await b.submit(i), false);
    expect(b.phase, CallOutboxPhase.unavailable);
    expect(t.submits, 0);
    a.ns = CallOutboxNamespace('d', 'i', 'a' * 64);
    final unread = Store()..readFail = true;
    expect(outbox(a, unread, t).phase, CallOutboxPhase.unavailable);
    final corrupt = Store()
      ..state = CallOutboxLedger(1, [
        CallIntent(
          id: 'bad',
          scope: scope(),
          offer: offer(),
          snapshotRevision: 1,
          choice: CallReviewChoice.accept,
          status: CallIntentStatus.prepared,
        ),
      ]);
    expect(outbox(a, corrupt, t).phase, CallOutboxPhase.unavailable);
  });
  test(
    'revocation and expiry fail closed before dispatch, old scope ABA invalid',
    () async {
      final a = Authority(), s = Store(), t = Transport();
      final b = outbox(a, s, t);
      final original = a.s!;
      final i = b.stage(await handoff(a))!;
      a.s = scope(2);
      expect(await b.submit(i), false);
      a.s = original;
      expect(await b.submit(i), false);
      expect(t.submits, 0);
      expect(b.cancelPrepared(i), true);
      a.s = scope(3);
      final p = b.stage(await handoff(a, offer(2)))!;
      b.revoke();
      expect(await b.submit(p), false);
      expect(b.cancelPrepared(p), true);
      a.s = scope(4);
      final expired = b.stage(await handoff(a, offer(3)))!;
      a.now = 80;
      expect(await b.submit(expired), false);
      expect(t.submits, 0);
    },
  );
  test(
    'reentrant verifier invalidation cannot apply receipt; reconcile later',
    () async {
      final a = Authority(), s = Store(), t = Transport();
      final b = outbox(a, s, t);
      final i = b.stage(await handoff(a))!;
      t.onSubmit = (sent) {
        a.receipt = ReceiptEvidence.exact(sent);
        t.evidence = a.receipt;
      };
      a.onVerify = b.revoke;
      expect(await b.submit(i), false);
      expect(b.phase, CallOutboxPhase.uncertain);
      expect(t.submits, 1);
      a.onVerify = null;
      a.s = null;
      expect(await b.reconcile(b.currentIntent!), true);
    },
  );
  testWidgets(
    'timeout holds actual in-flight latch; late error never resubmits',
    (tester) async {
      final a = Authority(), s = Store(), t = Transport();
      final b = outbox(a, s, t);
      final i = b.stage(
        await tester.runAsync(() => handoff(a)) ??
            (throw StateError('fixture')),
      )!;
      t.pending = Completer<Object>();
      final send = b.submit(i);
      await tester.pump(const Duration(seconds: 16));
      expect(await send, false);
      expect(b.phase, CallOutboxPhase.uncertain);
      expect(await b.reconcile(b.currentIntent!), false);
      expect(t.reads, 0);
      t.pending!.completeError(StateError('late'));
      await tester.pump();
      t.pending = null;
      final u = b.currentIntent!;
      a.receipt = ReceiptEvidence.exact(u, CallReceiptResolution.rejected);
      t.evidence = a.receipt;
      expect(await b.reconcile(u), true);
      expect(t.submits, 1);
    },
  );
  test('clock rollback cannot dispatch or reconcile and unknown first revoke blocks stale scope', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    final h = await handoff(a);
    b.revoke();
    expect(b.stage(h), isNull);
    a.s = scope(2);
    final p = b.stage(await handoff(a))!;
    a.now = 0;
    expect(await b.submit(p), false);
    expect(t.submits, 0);
  });
  test(
    'local handoff invalidated by review refresh cannot stage or submit',
    () async {
      final a = Authority(), s = Store(), t = Transport();
      final b = outbox(a, s, t);
      a.snapshot = VerifiedCallSnapshot(
        scope: a.s!,
        revision: 1,
        offer: offer(),
      );
      final c = IncomingCallReview(authority: a, enabled: true);
      expect(await c.refresh(), true);
      final h = c.takeForOutbox(
        c.prepareDecision(c.currentReview!, CallReviewChoice.accept)!,
      )!;
      final i = b.stage(h)!;
      a.snapshot = VerifiedCallSnapshot(
        scope: a.s!,
        revision: 2,
        offer: offer(2),
      );
      expect(await c.refresh(), true);
      expect(h.isCurrent, false);
      expect(await b.submit(i), false);
      expect(t.submits, 0);
      expect(b.cancelPrepared(i), true);
      final h2 = c.takeForOutbox(
        c.prepareDecision(c.currentReview!, CallReviewChoice.decline)!,
      )!;
      c.invalidate();
      expect(b.stage(h2), isNull);
    },
  );
  test(
    'mismatched exact action/revision/offer receipts never clear uncertainty',
    () async {
      final a = Authority(), s = Store(), t = Transport();
      final b = outbox(a, s, t);
      final i = b.stage(await handoff(a))!;
      expect(await b.submit(i), false);
      final u = b.currentIntent!;
      for (final r in [
        ReceiptEvidence(
          u.id,
          u.scope.device,
          u.scope.session,
          u.offer.invitationId,
          u.offer.callId,
          u.offer.version,
          u.snapshotRevision,
          CallReviewChoice.decline,
          CallReceiptResolution.recorded,
          'r',
        ),
        ReceiptEvidence(
          u.id,
          u.scope.device,
          u.scope.session,
          u.offer.invitationId,
          u.offer.callId,
          u.offer.version,
          u.snapshotRevision + 1,
          u.choice,
          CallReceiptResolution.recorded,
          'r',
        ),
        ReceiptEvidence(
          u.id,
          u.scope.device,
          u.scope.session,
          'other',
          u.offer.callId,
          u.offer.version,
          u.snapshotRevision,
          u.choice,
          CallReceiptResolution.recorded,
          'r',
        ),
        ReceiptEvidence(
          u.id,
          u.scope.device,
          'other',
          u.offer.invitationId,
          u.offer.callId,
          u.offer.version,
          u.snapshotRevision,
          u.choice,
          CallReceiptResolution.recorded,
          'r',
        ),
      ]) {
        a.receipt = r;
        t.evidence = r;
        expect(await b.reconcile(u), false);
        expect(b.currentIntent, same(u));
      }
      a.receipt = ReceiptEvidence.exact(u);
      t.evidence = a.receipt;
      expect(await b.reconcile(u), true);
    },
  );
  test('reentrant authorization or expiry after durable uncertainty never dispatches', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    final h = await handoff(a);
    a.onAuthorize = b.revoke;
    expect(b.stage(h), isNull);
    expect(s.state.entries, isEmpty);
    a.onAuthorize = null;
    a.s = scope(2);
    final p = b.stage(await handoff(a))!;
    a.onAuthorize = () {
      if (s.state.entries.single.status == CallIntentStatus.uncertain) {
        a.now = 80;
      }
    };
    expect(await b.submit(p), false);
    expect(s.state.entries.single.status, CallIntentStatus.uncertain);
    expect(t.submits, 0);
  });
  test('expired short submit grant after review callback advances time cannot dispatch', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    a.now = 10;
    final p = b.stage(await handoff(a))!;
    a.submitDeadline = 20;
    int? clocks;
    a.onAuthorize = () {
      if (s.state.entries.single.status == CallIntentStatus.uncertain) {
        clocks = 0;
      }
    };
    a.onClock = () {
      if (clocks != null) {
        clocks = clocks! + 1;
        if (clocks == 3) a.now = 25;
      }
    };
    expect(await b.submit(p), false);
    expect(a.now, 25);
    expect(s.state.entries.single.status, CallIntentStatus.uncertain);
    expect(t.submits, 0);
  });
  test('receipt cannot become terminal when post-verifier review callback expires grant', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    a.now = 10;
    final p = b.stage(await handoff(a))!;
    t.onSubmit = (sent) {
      a.receipt = ReceiptEvidence.exact(sent);
      t.evidence = a.receipt;
    };
    int? clocks;
    bool verified = false;
    a.onVerify = () {
      verified = true;
      a.submitDeadline = 20;
    };
    a.onAuthorize = () {
      if (verified) clocks = 0;
    };
    a.onClock = () {
      if (clocks != null) {
        clocks = clocks! + 1;
        if (clocks == 3) a.now = 25;
      }
    };
    expect(await b.submit(p), false);
    expect(t.submits, 1);
    expect(a.now, 25);
    expect(s.state.entries.single.status, CallIntentStatus.uncertain);
    a.onClock = null;
    a.onAuthorize = null;
    a.onVerify = null;
    expect(await b.reconcile(b.currentIntent!), true);
  });
  test('restart after terminal rejects both exact old scope and different same epoch; higher allowed', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    final old = a.s!;
    final p = b.stage(await handoff(a))!;
    expect(b.cancelPrepared(p), true);
    s.restart();
    final restarted = outbox(a, s, t);
    expect(restarted.terminalHistory.single.id, p.id);
    expect(
      restarted.stage(await handoff(a, offer(1, 80, 'another'))),
      isNull,
      reason: 'same old binding after restart',
    );
    a.s = CallReviewScope(
      device: old.device,
      session: 'different-session',
      installation: old.installation,
      coreDigest: old.coreDigest,
      authEpoch: old.authEpoch,
      deadline: old.deadline,
    );
    expect(
      restarted.stage(await handoff(a, offer(1, 80, 'another'))),
      isNull,
      reason: 'same epoch different session',
    );
    a.s = scope(2);
    expect(
      restarted.stage(await handoff(a, offer(1, 80, 'another'))),
      isNotNull,
    );
    expect(t.submits, 0);
  });
  test('restart uncertain retains exact old reconciliation without admitting same epoch stage', () async {
    final a = Authority(), s = Store(), t = Transport();
    final b = outbox(a, s, t);
    final old = a.s!;
    final p = b.stage(await handoff(a))!;
    expect(await b.submit(p), false);
    s.restart();
    final restarted = outbox(a, s, t);
    final u = restarted.currentIntent!;
    expect(u.id, p.id);
    expect(u.status, CallIntentStatus.uncertain);
    a.receipt = ReceiptEvidence.exact(u, CallReceiptResolution.notApplied);
    t.evidence = a.receipt;
    a.s = null;
    expect(await restarted.reconcile(u), true);
    a.s = old;
    expect(restarted.stage(await handoff(a, offer(1, 80, 'new'))), isNull);
    a.s = scope(2);
    expect(restarted.stage(await handoff(a, offer(1, 80, 'new'))), isNotNull);
    expect(t.submits, 1);
  });
}
