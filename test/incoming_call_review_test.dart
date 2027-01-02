import 'dart:async';
import 'dart:convert';

import 'package:familiar/features/incoming_call/domain/incoming_call_review.dart';
import 'package:flutter_test/flutter_test.dart';

const generic =
    '{"aps":{"alert":{"title":"Ассистесса","body":"Откройте Familiar"}},"event":"attention_available"}';
CallReviewScope scope([int epoch = 1, int deadline = 100]) => CallReviewScope(
  device: 'device',
  session: 'session-$epoch',
  installation: 'install',
  coreDigest: 'a' * 64,
  authEpoch: epoch,
  deadline: deadline,
);
IncomingCallOffer offer([
  int version = 1,
  int deadline = 80,
  String call = 'call',
  String id = 'invite',
]) => IncomingCallOffer(
  invitationId: id,
  callId: call,
  version: version,
  deadline: deadline,
);

class Authority implements IncomingCallReviewAuthority {
  CallReviewScope? s = scope();
  int now = 1, reads = 0, verifies = 0;
  Object evidence = Object();
  VerifiedCallSnapshot? next;
  Completer<Object>? pending;
  bool clockFails = false, readFails = false, verifyFails = false;
  void Function()? onScope, onVerify, onRead;
  @override
  CallReviewScope? currentScope() {
    onScope?.call();
    return s;
  }

  @override
  int monotonicNow() {
    if (clockFails) throw StateError('clock');
    return now;
  }

  @override
  Future<Object> readSnapshot(CallReviewScope exactScope) {
    reads++;
    onRead?.call();
    if (readFails) throw StateError('read');
    return pending?.future ?? Future.value(evidence);
  }

  @override
  VerifiedCallSnapshot? verifySnapshot(Object e, CallReviewScope exactScope) {
    verifies++;
    onVerify?.call();
    if (verifyFails) throw StateError('verify');
    return identical(e, evidence) ? next : null;
  }

  void snapshot(int rev, IncomingCallOffer? o, [CallReviewScope? foreign]) {
    next = VerifiedCallSnapshot(scope: foreign ?? s!, revision: rev, offer: o);
  }
}

void main() {
  test(
    'default unavailable; generic hint alone cannot read/ring or reveal call',
    () async {
      final a = Authority();
      a.snapshot(1, offer());
      final off = IncomingCallReview(authority: a);
      expect(off.noteAttention(utf8.encode(generic)), false);
      expect(await off.refresh(), false);
      expect(off.phase, IncomingCallReviewPhase.disabled);
      expect(a.reads, 0);
      final c = IncomingCallReview(authority: a, enabled: true);
      expect(c.noteAttention(utf8.encode(generic)), true);
      expect(c.attentionPending, true);
      expect(c.currentReview, isNull);
      expect(a.reads, 0);
      for (final bad in [
        '{}',
        generic.replaceFirst('attention_available', 'incoming_call'),
        generic.replaceFirst('Familiar', 'https://x'),
        generic.replaceFirst('Familiar', 'Familiar Alice'),
        ' $generic',
      ]) {
        expect(c.noteAttention(utf8.encode(bad)), false);
      }
      expect(c.noteAttention([255]), false);
      expect(c.noteAttention(List.filled(257, 0)), false);
      expect(await c.refresh(), true);
      expect(c.attentionPending, false);
      expect(c.currentReview!.offer.invitationId, 'invite');
      expect(a.reads, 1);
      expect(a.verifies, 1);
    },
  );
  test(
    'exact verified offer, local accept/cancel/decline handoff and duplicates',
    () async {
      final a = Authority();
      a.snapshot(1, offer());
      final c = IncomingCallReview(authority: a, enabled: true);
      expect(await c.refresh(), true);
      final r = c.currentReview!;
      final first = c.prepareDecision(r, CallReviewChoice.accept)!;
      expect(c.phase, IncomingCallReviewPhase.draftPrepared);
      expect(c.prepareDecision(r, CallReviewChoice.accept), isNull);
      expect(c.cancelDraft(first), true);
      expect(c.takeDraft(first), isNull);
      final second = c.prepareDecision(r, CallReviewChoice.decline)!;
      expect(c.takeDraft(second), same(second));
      expect(c.takeDraft(second), isNull);
      expect(c.prepareDecision(r, CallReviewChoice.accept), isNull);
      expect(a.reads, 1);
      a.snapshot(2, offer());
      expect(await c.refresh(), true);
      expect(c.prepareDecision(r, CallReviewChoice.accept), isNull);
      expect(
        c.prepareDecision(c.currentReview!, CallReviewChoice.accept),
        isNull,
      );
      a.snapshot(3, offer(2));
      expect(await c.refresh(), true);
      expect(
        c.prepareDecision(c.currentReview!, CallReviewChoice.accept),
        isNotNull,
      );
    },
  );
  test(
    'foreign scope, invalid evidence, malformed IDs and no offer clear review',
    () async {
      final a = Authority();
      final c = IncomingCallReview(authority: a, enabled: true);
      a.snapshot(1, offer(), scope());
      expect(await c.refresh(), false);
      expect(c.currentReview, isNull);
      a.snapshot(2, offer(1, 80, 'bad call'));
      expect(await c.refresh(), false);
      a.snapshot(3, offer());
      a.pending = Completer<Object>()..complete(Object());
      expect(await c.refresh(), false);
      a.pending = null;
      a.snapshot(4, offer());
      expect(await c.refresh(), true);
      a.snapshot(5, null);
      expect(await c.refresh(), true);
      expect(c.phase, IncomingCallReviewPhase.noOffer);
      expect(c.currentReview, isNull);
      a.snapshot(6, offer());
      expect(
        await c.refresh(),
        false,
        reason: 'withdrawn version cannot reappear',
      );
    },
  );
  test('snapshot replay, conflicting same revision, stable offer identity and deadline', () async {
    final a = Authority();
    final c = IncomingCallReview(authority: a, enabled: true);
    a.snapshot(5, offer(2));
    expect(await c.refresh(), true);
    a.snapshot(4, offer(2));
    expect(await c.refresh(), false);
    a.snapshot(5, offer(2, 79));
    expect(await c.refresh(), false);
    a.snapshot(6, offer(1));
    expect(await c.refresh(), false);
    a.snapshot(7, offer(2, 80, 'other'));
    expect(await c.refresh(), false);
    a.snapshot(8, offer(2, 90));
    expect(await c.refresh(), false);
    a.snapshot(9, offer(3));
    expect(await c.refresh(), true);
  });
  test('expiry and malformed scope or deadline do not expose draft', () async {
    final a = Authority();
    final c = IncomingCallReview(authority: a, enabled: true);
    a.snapshot(1, offer(1, 101));
    expect(await c.refresh(), false);
    a.snapshot(2, offer());
    expect(await c.refresh(), true);
    final r = c.currentReview!;
    final draft = c.prepareDecision(r, CallReviewChoice.accept)!;
    a.now = 80;
    expect(c.currentDraft, isNull);
    expect(c.takeDraft(draft), isNull);
    expect(c.currentReview, isNull);
    expect(c.phase, IncomingCallReviewPhase.unavailable);
    a.s = CallReviewScope(
      device: '',
      session: 's',
      installation: 'i',
      coreDigest: 'x',
      authEpoch: 2,
      deadline: 200,
    );
    a.snapshot(3, offer(1, 180));
    expect(await c.refresh(), false);
  });
  test('scope replacement and same-epoch ABA invalidated; fresh higher epoch required', () async {
    final a = Authority();
    final c = IncomingCallReview(authority: a, enabled: true);
    a.snapshot(1, offer());
    expect(await c.refresh(), true);
    final old = c.currentReview!;
    final draft = c.prepareDecision(old, CallReviewChoice.accept)!;
    a.s = scope();
    a.snapshot(2, offer());
    expect(c.takeDraft(draft), isNull);
    expect(await c.refresh(), false);
    a.s = scope(2);
    a.snapshot(1, offer());
    expect(await c.refresh(), true);
    expect(c.prepareDecision(old, CallReviewChoice.accept), isNull);
    c.invalidate();
    expect(c.currentReview, isNull);
    expect(await c.refresh(), false);
    a.s = scope(3);
    a.snapshot(1, offer());
    expect(await c.refresh(), true);
    c.dispose();
    expect(await c.refresh(), false);
    expect(c.currentReview, isNull);
  });
  test(
    'async read invalidation, no overlap, no stale result from old scope',
    () async {
      final a = Authority();
      final c = IncomingCallReview(authority: a, enabled: true);
      a.snapshot(1, offer());
      a.pending = Completer<Object>();
      final run = c.refresh();
      expect(await c.refresh(), false);
      expect(a.reads, 1);
      c.invalidate();
      a.s = scope(2);
      a.pending!.complete(a.evidence);
      expect(await run, false);
      expect(c.currentReview, isNull);
      expect(a.verifies, 0);
      a.pending = null;
      a.snapshot(1, offer());
      expect(await c.refresh(), true);
    },
  );
  test(
    'reentrant verifier/authority cannot publish after invalidation',
    () async {
      final a = Authority();
      final c = IncomingCallReview(authority: a, enabled: true);
      a.snapshot(1, offer());
      a.onVerify = c.invalidate;
      expect(await c.refresh(), false);
      expect(c.currentReview, isNull);
      a.onVerify = null;
      a.s = scope(2);
      a.snapshot(1, offer());
      a.onRead = c.invalidate;
      expect(await c.refresh(), false);
      expect(c.currentReview, isNull);
      a.onRead = null;
      a.s = scope(3);
      a.snapshot(1, offer());
      a.onScope = c.invalidate;
      expect(await c.refresh(), false);
      expect(c.currentReview, isNull);
    },
  );
  test(
    'clock rollback permanent, transport and verification errors fail closed',
    () async {
      final a = Authority();
      final c = IncomingCallReview(authority: a, enabled: true);
      a.snapshot(1, offer());
      a.clockFails = true;
      expect(await c.refresh(), false);
      a.clockFails = false;
      a.readFails = true;
      expect(await c.refresh(), false);
      a.readFails = false;
      a.verifyFails = true;
      expect(await c.refresh(), false);
      a.verifyFails = false;
      expect(await c.refresh(), true);
      a.now = 0;
      expect(c.currentReview, isNull);
      a.now = 2;
      a.s = scope(2);
      a.snapshot(1, offer());
      expect(await c.refresh(), false);
    },
  );
  testWidgets(
    'bounded read timeout ignores late errors and never retries automatically',
    (tester) async {
      final a = Authority();
      final c = IncomingCallReview(authority: a, enabled: true);
      a.snapshot(1, offer());
      a.pending = Completer<Object>();
      final old = c.refresh();
      await tester.pump(const Duration(seconds: 16));
      expect(await old, false);
      expect(c.phase, IncomingCallReviewPhase.unavailable);
      expect(a.reads, 1);
      expect(await c.refresh(), false);
      expect(a.reads, 1, reason: 'underlying timed-out read still in flight');
      a.pending!.completeError(StateError('late synthetic error'));
      await tester.pump();
      expect(c.currentReview, isNull);
      expect(a.verifies, 0);
    },
  );
  test('reentrant invalidation still drains issued failing future', () async {
    final a = Authority();
    final c = IncomingCallReview(authority: a, enabled: true);
    a.snapshot(1, offer());
    a.pending = Completer<Object>();
    a.onRead = c.invalidate;
    final running = c.refresh();
    a.pending!.completeError(StateError('late synthetic'));
    expect(await running, false);
    expect(c.currentReview, isNull);
    expect(a.verifies, 0);
  });
  test('observed scope replacement A to B to A cannot revive old review or decision', () async {
    final a = Authority();
    final c = IncomingCallReview(authority: a, enabled: true);
    final original = a.s!;
    a.snapshot(1, offer());
    expect(await c.refresh(), true);
    final old = c.currentReview!;
    final draft = c.prepareDecision(old, CallReviewChoice.accept)!;
    final newer = scope(2);
    a.s = newer;
    expect(c.currentReview, isNull);
    expect(c.takeDraft(draft), isNull);
    a.s = original;
    a.snapshot(1, offer());
    expect(await c.refresh(), false);
    expect(c.currentReview, isNull);
    expect(c.prepareDecision(old, CallReviewChoice.accept), isNull);
    // Rollback after observing B conservatively retires B as well.
    a.s = newer;
    a.snapshot(1, offer());
    expect(await c.refresh(), false);
    a.s = scope(3);
    a.snapshot(1, offer());
    expect(await c.refresh(), true);
    expect(
      c.prepareDecision(c.currentReview!, CallReviewChoice.decline),
      isNotNull,
    );
  });
  test(
    'first admission reentrant invalidate retires exact returned old scope',
    () async {
      final a = Authority();
      final c = IncomingCallReview(authority: a, enabled: true);
      final original = a.s!;
      a.snapshot(1, offer());
      a.onScope = c.invalidate;
      expect(await c.refresh(), false);
      expect(a.reads, 0);
      a.onScope = null;
      a.s = original;
      a.snapshot(1, offer());
      expect(await c.refresh(), false);
      expect(a.reads, 0);
      a.s = scope(2);
      a.snapshot(1, offer());
      expect(await c.refresh(), true);
      expect(a.reads, 1);
    },
  );
  test(
    'unknown first invalidation is conservative until higher binding',
    () async {
      final a = Authority();
      final c = IncomingCallReview(authority: a, enabled: true);
      c.invalidate();
      a.snapshot(1, offer());
      expect(await c.refresh(), false);
      expect(a.reads, 0);
      expect(await c.refresh(), false);
      a.s = scope(2);
      a.snapshot(1, offer());
      expect(await c.refresh(), true);
    },
  );
  test('direct refresh observes replacement and rejects lower or same epoch object without getter', () async {
    final a = Authority();
    final c = IncomingCallReview(authority: a, enabled: true);
    final original = a.s!;
    a.snapshot(1, offer());
    expect(await c.refresh(), true);
    final newer = scope(2);
    a.s = newer;
    a.snapshot(1, offer());
    expect(await c.refresh(), true);
    a.s = original;
    a.snapshot(9, offer());
    expect(await c.refresh(), false);
    expect(c.currentReview, isNull);
    a.s = newer;
    a.snapshot(9, offer());
    expect(await c.refresh(), false);
    final fresh = scope(3);
    a.s = fresh;
    a.snapshot(1, offer());
    expect(await c.refresh(), true);
    a.s = scope(3);
    a.snapshot(2, offer());
    expect(await c.refresh(), false);
    a.s = fresh;
    a.snapshot(2, offer());
    expect(await c.refresh(), false);
    a.s = scope(4);
    a.snapshot(1, offer());
    expect(await c.refresh(), true);
  });
  test(
    'logout absence retires observed binding, stale async cannot revive',
    () async {
      final a = Authority();
      final c = IncomingCallReview(authority: a, enabled: true);
      final original = a.s!;
      a.snapshot(1, offer());
      a.pending = Completer<Object>();
      final pending = c.refresh();
      a.s = null;
      a.pending!.complete(a.evidence);
      expect(await pending, false);
      a.pending = null;
      a.s = original;
      a.snapshot(2, offer());
      expect(await c.refresh(), false);
      expect(c.currentReview, isNull);
      a.s = scope(2);
      a.snapshot(1, offer());
      expect(await c.refresh(), true);
    },
  );
}
