import 'package:familiar/features/incoming_call/domain/incoming_call_review.dart';
import 'package:familiar/features/incoming_call/domain/call_decision_outbox.dart';
import 'package:familiar/features/incoming_call/presentation/incoming_invitation_cubit.dart';
import 'package:familiar/features/incoming_call/presentation/incoming_invitation_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'call_decision_outbox_test.dart' show Authority, Store, Transport, offer;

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
}
