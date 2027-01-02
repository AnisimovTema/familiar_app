import 'package:familiar/features/incoming_call/domain/incoming_call_review.dart';
import 'package:familiar/features/incoming_call/domain/call_decision_outbox.dart';
import 'package:familiar/features/incoming_call/presentation/incoming_invitation_cubit.dart';
import 'package:familiar/features/incoming_call/presentation/incoming_invitation_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'call_decision_outbox_test.dart'
    show Authority, Store, Transport, offer, scope;

class Fixture {
  final a = Authority(), store = Store(), transport = Transport();
  late final review = IncomingCallReview(authority: a, enabled: true);
  late final outbox = CallDecisionOutbox(
    authority: a,
    store: store,
    transport: transport,
    enabled: true,
  );
  late final cubit = IncomingInvitationCubit(review: review, outbox: outbox);
  Fixture() {
    a.snapshot = VerifiedCallSnapshot(scope: a.s!, revision: 1, offer: offer());
  }
}

void main() {
  test('default service disabled, no action and no fake media', () async {
    final c = IncomingInvitationCubit();
    c.resume();
    await c.refresh(c.state);
    expect(c.state.phase, InvitationViewPhase.disabled);
    expect(c.state.mediaConnected, false);
    await c.close();
  });
  test('verified fixture stage local only, exact stale UI ignored, cancel preserves terminal record', () async {
    final f = Fixture(), c = f.cubit;
    c.resume();
    await c.refresh(c.state);
    expect(c.state.phase, InvitationViewPhase.invitation);
    final old = c.state;
    c.choose(old, CallReviewChoice.accept);
    expect(c.state.phase, InvitationViewPhase.draft);
    c.cancelDraft(c.state);
    expect(c.state.phase, InvitationViewPhase.invitation);
    c.choose(old, CallReviewChoice.decline);
    expect(c.state.phase, InvitationViewPhase.invitation);
    c.choose(c.state, CallReviewChoice.decline);
    c.queue(c.state);
    expect(c.state.phase, InvitationViewPhase.queued);
    expect(f.store.state.entries.single.status, CallIntentStatus.prepared);
    expect(f.transport.submits, 0);
    expect(c.state.mediaConnected, false);
    c.cancelQueued(c.state);
    expect(c.state.phase, InvitationViewPhase.cancelled);
    expect(
      f.store.state.entries.single.status,
      CallIntentStatus.cancelledLocally,
    );
    expect(f.transport.submits, 0);
    await c.close();
  });
  test('expired offer and stale draft cannot queue; unverified snapshot cannot show invitation', () async {
    final f = Fixture(), c = f.cubit;
    c.resume();
    await c.refresh(c.state);
    c.choose(c.state, CallReviewChoice.accept);
    final draft = c.state;
    f.a.now = 81;
    c.checkFreshness();
    expect(c.state.phase, InvitationViewPhase.unavailable);
    c.queue(draft);
    expect(f.store.state.entries, isEmpty);
    expect(f.transport.submits, 0);
    await c.close();
    final bad = Fixture();
    bad.a.snapshot = null;
    bad.cubit.resume();
    await bad.cubit.refresh(bad.cubit.state);
    expect(bad.cubit.state.phase, InvitationViewPhase.unavailable);
    await bad.cubit.close();
  });
  testWidgets(
    'actual panel fixture review and local queue shows no identity or connection',
    (tester) async {
      final f = Fixture();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                IncomingInvitationPanel(createController: () => f.cubit),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('invitationRefresh')));
      await tester.pumpAndSettle();
      expect(
        find.text('Verified invitation · caller name not supplied'),
        findsOneWidget,
      );
      expect(find.text('invite'), findsNothing);
      expect(find.text('call'), findsNothing);
      await tester.tap(find.byKey(const Key('invitationAccept')));
      await tester.pumpAndSettle();
      expect(find.text('Local decision draft · not sent'), findsOneWidget);
      expect(f.store.state.entries, isEmpty);
      await tester.tap(find.byKey(const Key('invitationQueue')));
      await tester.pumpAndSettle();
      expect(find.text('Decision saved locally · not sent'), findsOneWidget);
      expect(find.text('Call audio not connected'), findsOneWidget);
      expect(f.transport.submits, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(f.cubit.isClosed, true);
    },
  );
  test(
    'reentrant revoke during staging cannot publish queued or dispatch',
    () async {
      final f = Fixture(), c = f.cubit;
      c.resume();
      await c.refresh(c.state);
      c.choose(c.state, CallReviewChoice.accept);
      f.a.onAuthorize = c.suspend;
      c.queue(c.state);
      expect(c.state.phase, InvitationViewPhase.disabled);
      expect(f.store.state.entries, isEmpty);
      expect(f.transport.submits, 0);
      await c.close();
    },
  );
  testWidgets('default mounted panel is truthful and has no review actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: IncomingInvitationPanel())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Invitation service not connected'), findsOneWidget);
    expect(find.byKey(const Key('invitationRefresh')), findsNothing);
    expect(find.byKey(const Key('invitationAccept')), findsNothing);
    expect(find.byKey(const Key('invitationDecline')), findsNothing);
    expect(find.text('Call audio not connected'), findsOneWidget);
  });
  test('expired offer with live exact scope permits explicit unsent cancellation, terminal permits a new invitation', () async {
    final f = Fixture(), c = f.cubit;
    c.resume();
    await c.refresh(c.state);
    c.choose(c.state, CallReviewChoice.accept);
    c.queue(c.state);
    expect(c.state.phase, InvitationViewPhase.queued);
    final stale = c.state;
    f.a.now = 81;
    c.checkFreshness();
    expect(c.state.phase, InvitationViewPhase.recoveryRequired);
    c.cancelQueued(stale);
    expect(f.store.state.entries.single.status, CallIntentStatus.prepared);
    c.cancelQueued(c.state);
    expect(c.state.phase, InvitationViewPhase.cancelled);
    expect(
      f.store.state.entries.single.status,
      CallIntentStatus.cancelledLocally,
    );
    await c.refresh(c.state);
    expect(c.state.phase, InvitationViewPhase.unavailable);
    f.a.snapshot = VerifiedCallSnapshot(
      scope: f.a.s!,
      revision: 2,
      offer: offer(1, 95, 'new-invite', 'new-call'),
    );
    await c.refresh(c.state);
    expect(c.state.phase, InvitationViewPhase.invitation);
    c.choose(c.state, CallReviewChoice.decline);
    c.queue(c.state);
    expect(c.state.phase, InvitationViewPhase.queued);
    expect(f.store.state.entries.length, 2);
    expect(f.transport.submits, 0);
    await c.close();
  });
  test('expired or replaced authorization cannot cancel old prepared; no duplicate action after terminal', () async {
    final f = Fixture(), c = f.cubit;
    c.resume();
    await c.refresh(c.state);
    c.choose(c.state, CallReviewChoice.accept);
    c.queue(c.state);
    final prior = c.state;
    f.a.s = scope(2);
    c.checkFreshness();
    expect(c.state.phase, InvitationViewPhase.recoveryBlocked);
    c.cancelQueued(prior);
    c.cancelQueued(c.state);
    expect(f.store.state.entries.single.status, CallIntentStatus.prepared);
    expect(f.transport.submits, 0);
    await c.close();
    final g = Fixture(), d = g.cubit;
    d.resume();
    await d.refresh(d.state);
    d.choose(d.state, CallReviewChoice.accept);
    d.queue(d.state);
    g.a.now = 101;
    d.checkFreshness();
    expect(d.state.phase, InvitationViewPhase.recoveryBlocked);
    expect(g.store.state.entries.single.status, CallIntentStatus.prepared);
    await d.close();
    final h = Fixture(), e = h.cubit;
    e.resume();
    await e.refresh(e.state);
    e.choose(e.state, CallReviewChoice.accept);
    e.queue(e.state);
    e.cancelQueued(e.state);
    await e.refresh(e.state);
    expect(e.state.phase, InvitationViewPhase.unavailable);
    expect(h.store.state.entries.length, 1);
    expect(h.transport.submits, 0);
    await e.close();
  });
}
