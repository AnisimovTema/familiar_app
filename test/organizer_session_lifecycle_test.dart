import 'dart:async';

import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/organizer/domain/organizer_read.dart';
import 'package:familiar/features/organizer/presentation/organizer_read_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'organizer_read_bloc_test.dart' show FakeOrganizerRead, personal, item;
import 'quick_notes_widget_test.dart' show key, tap, size;

const goal = (kind: OrganizerReadKind.goal, id: 1);

class DelayedDetailRepo extends FakeOrganizerRead {
  Completer<OrganizerReadItem>? delayedDetail;
  Completer<OrganizerReadChildrenPage>? delayedChildren;
  int childrenCalls = 0;
  @override
  Future<OrganizerReadItem> detail(
    OrganizerReadScope scope,
    OrganizerReadKey key,
  ) => delayedDetail?.future ?? super.detail(scope, key);
  @override
  Future<OrganizerReadChildrenPage> children(
    OrganizerReadScope scope,
    OrganizerReadKey key, {
    required int? cursor,
    required int limit,
  }) {
    childrenCalls++;
    return delayedChildren?.future ??
        super.children(scope, key, cursor: cursor, limit: limit);
  }

  Future<OrganizerReadChildrenPage> verifiedChildren() =>
      super.children(personal, goal, cursor: null, limit: 20);
}

void completeLists(FakeOrganizerRead repo, int offset, int id) {
  for (final r in repo.requests.skip(offset).take(2)) {
    r.completer.complete(
      OrganizerReadPage(
        scope: personal,
        kind: r.kind,
        cursor: r.cursor,
        limit: r.limit,
        hasMore: false,
        nextCursor: null,
        items: [item(r.kind, id)],
      ),
    );
  }
}

void main() {
  test(
    'closing bound view clears lists, prevents implicit refresh, and reopening same session discards old replies',
    () async {
      final repo = FakeOrganizerRead()..delay = true,
          bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      expect(bloc.bindAppSession('app-session-one'), true);
      final old = bloc.refresh();
      expect(repo.requests.length, 2);
      bloc.clearVisible();
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
      await bloc.refresh();
      expect(repo.requests.length, 2);
      expect(bloc.bindAppSession('app-session-one'), true);
      final fresh = bloc.refresh();
      expect(repo.requests.length, 4);
      completeLists(repo, 2, 2);
      await fresh;
      completeLists(repo, 0, 1);
      await old;
      expect(bloc.state.collection(OrganizerReadKind.task).items.single.id, 2);
      bloc.clearVisible();
      expect(bloc.state.collections, isEmpty);
      await bloc.refresh();
      expect(repo.requests.length, 4);
    },
  );
  test(
    'late detail and child replies cannot rehydrate route after close or a foreign app session',
    () async {
      final repo = DelayedDetailRepo(),
          bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      expect(bloc.bindAppSession('app-session-one'), true);
      await bloc.refresh();
      await bloc.loadDetail(goal);
      expect(bloc.state.details[goal]!.children, isNotEmpty);
      repo.delayedChildren = Completer<OrganizerReadChildrenPage>();
      final pendingChildren = bloc.loadDetail(goal);
      await pumpEventQueue();
      expect(repo.childrenCalls, 2);
      bloc.clearVisible();
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
      expect(bloc.bindAppSession('app-session-one'), true);
      await bloc.refresh();
      repo.delayedChildren!.complete(await repo.verifiedChildren());
      await pendingChildren;
      expect(bloc.state.details, isEmpty);
      repo.delayedDetail = Completer<OrganizerReadItem>();
      final pendingDetail = bloc.loadDetail(goal);
      await pumpEventQueue();
      bloc.clearVisible();
      expect(bloc.bindAppSession('app-session-two'), false);
      repo.delayedDetail!.complete(
        item(OrganizerReadKind.goal, 1, note: 'Synthetic late note'),
      );
      await pendingDetail;
      expect(bloc.state.revoked, true);
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
      expect(repo.childrenCalls, 2);
      expect(bloc.bindAppSession('app-session-one'), false);
      await bloc.refresh();
      expect(bloc.state.revoked, true);
    },
  );
  test(
    'missing app identity denies fixture; Core revoke remains independent within same valid app session',
    () async {
      final repo = FakeOrganizerRead()..delay = true,
          wrong = OrganizerReadBloc(repo, personal),
          bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await wrong.close();
        await bloc.close();
        await repo.close();
      });
      expect(wrong.bindAppSession(null), false);
      await wrong.refresh();
      expect(repo.requests, isEmpty);
      expect(wrong.state.revoked, true);
      expect(bloc.bindAppSession('app-session-one'), true);
      final pending = bloc.refresh();
      expect(repo.requests.length, 2);
      repo.revoke();
      completeLists(repo, 0, 1);
      await pending;
      expect(bloc.state.revoked, true);
      expect(bloc.state.details, isEmpty);
      expect(bloc.state.collections, isEmpty);
      bloc.clearVisible();
      expect(bloc.bindAppSession('app-session-one'), true);
      await bloc.refresh();
      expect(repo.requests.length, 2);
      expect(bloc.state.revoked, true);
    },
  );
  testWidgets(
    'actual profile read route: back/lock clear snapshots, same session reopens, signout denies old provider',
    (tester) async {
      size(tester, const Size(390, 844));
      final repo = FakeOrganizerRead(),
          bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await tester.pumpWidget(
        BlocProvider.value(
          value: bloc,
          child: FamiliarApp(repository: DemoChatRepository()),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'authDemoEntry');
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileOrganizer');
      expect(key('organizerReadItem:G1'), findsOneWidget);
      await tap(tester, 'organizerReadDetails:G1');
      expect(bloc.state.details[goal]!.children, isNotEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
      await tap(tester, 'profileOrganizer');
      expect(key('organizerReadItem:G1'), findsOneWidget);
      await tap(tester, 'organizerReadDetails:G1');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(key('organizerReadItem:G1'), findsNothing);
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileOrganizer');
      expect(key('organizerReadItem:G1'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileOrganizer');
      expect(key('organizerReadError'), findsOneWidget);
      expect(key('organizerReadItem:G1'), findsNothing);
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
      await tap(tester, 'organizerReadRefresh');
      expect(key('organizerReadError'), findsOneWidget);
      expect(key('organizerReadItem:G1'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
