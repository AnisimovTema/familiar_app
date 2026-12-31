// Synthetic fixture regression: unopened providers cannot follow a new session.
import 'dart:async';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/organizer/domain/organizer_read.dart';
import 'package:familiar/features/organizer/presentation/organizer_read_bloc.dart';
import 'package:familiar/features/schedule/domain/schedule.dart';
import 'package:familiar/features/schedule/domain/schedule_read.dart';
import 'package:familiar/features/schedule/presentation/schedule_read_bloc.dart';
import 'package:familiar/features/project_organizer/presentation/project_organizer_read_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'organizer_read_bloc_test.dart' show FakeOrganizerRead;
import 'schedule_read_bloc_test.dart' as schedule;
import 'support/project_organizer_fixture_rows.dart' as project;
import 'workspace_widget_test.dart' show size, tap, key;

class ScheduleAuditRepo implements ScheduleReadRepository {
  static const scope = ScheduleReadScope.personal();
  final changes = StreamController<ScheduleReadScope>.broadcast(sync: true);
  final stamp = Object();
  int calls = 0;
  @override
  Object? scopeStamp(ScheduleReadScope value) => value == scope ? stamp : null;
  @override
  Stream<ScheduleReadScope> get invalidatedScopes => changes.stream;
  @override
  Future<ScheduleReadPage> load(
    ScheduleReadScope scope,
    ScheduleKind kind, {
    String? cursor,
    required int limit,
  }) async {
    calls++;
    return ScheduleReadPage(
      scope: scope,
      kind: kind,
      cursor: cursor,
      limit: limit,
      items: kind == ScheduleKind.reminder
          ? [
              ScheduleReadItem(
                scope: scope,
                kind: kind,
                id: 'audit',
                title: 'Unopened schedule synthetic',
                trigger: ScheduleReadInstant(
                  instant: DateTime.utc(2026, 12, 30, 7),
                  sourceText: '2026-12-30T07:00:00.000000+00:00',
                  zone: 'UTC+03:00',
                ),
                status: ScheduleReadStatus.pending,
                reminderState: ScheduleReminderState.pending,
              ),
            ]
          : [],
    );
  }

  Future<void> close() => changes.close();
}

void main() {
  test(
    'observing identity does not authorize or open an organizer route',
    () async {
      final repo = FakeOrganizerRead()..delay = true;
      final bloc = OrganizerReadBloc(repo, const OrganizerReadScope.personal());
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      bloc.observeAppSession(null);
      expect(bloc.state.revoked, false);
      bloc.observeAppSession('one');
      await bloc.refresh();
      expect(repo.requests, isEmpty);
      bloc.observeAppSession(null);
      expect(bloc.state.revoked, true);
      bloc.observeAppSession('two');
      expect(bloc.bindAppSession('two'), false);
      expect(bloc.bindAppSession('one'), false);
      await bloc.refresh();
      expect(repo.requests, isEmpty);
    },
  );

  test(
    'schedule observes without reading, suppresses stale response, and reopens only same session',
    () async {
      final repo = schedule.FakeScheduleReadRepository();
      final bloc = ScheduleReadBloc(repo, schedule.scope);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      bloc.observeAppSession(null);
      expect(bloc.state.revoked, false);
      bloc.observeAppSession('one');
      await bloc.refresh();
      expect(repo.requests, isEmpty);
      expect(bloc.bindAppSession('one'), true);
      final old = bloc.refresh();
      expect(repo.requests.length, 2);
      bloc.clearVisible();
      await bloc.refresh();
      expect(repo.requests.length, 2);
      expect(bloc.bindAppSession('one'), true);
      final fresh = bloc.refresh();
      repo.answer(2, [schedule.row(ScheduleKind.reminder, 'fresh')]);
      repo.answer(3, []);
      await fresh;
      repo.answer(0, [schedule.row(ScheduleKind.reminder, 'late')]);
      repo.answer(1, []);
      await old;
      expect(
        bloc.state.collection(ScheduleKind.reminder).items.single.id,
        'fresh',
      );
      final pending = bloc.refresh();
      bloc.observeAppSession(null);
      bloc.observeAppSession('two');
      repo.answer(4, [schedule.row(ScheduleKind.reminder, 'foreign-session')]);
      repo.answer(5, []);
      await pending;
      bloc.clearVisible();
      expect(bloc.state.revoked, true);
      expect(bloc.state.collections, isEmpty);
      expect(bloc.bindAppSession('two'), false);
      expect(bloc.bindAppSession('one'), false);
      await bloc.refresh();
      expect(repo.requests.length, 6);
    },
  );

  testWidgets(
    'unopened fixture providers deny a new app session before any read',
    (tester) async {
      size(tester, const Size(390, 844));
      final orgRepo = FakeOrganizerRead()..delay = true,
          org = OrganizerReadBloc(orgRepo, const OrganizerReadScope.personal());
      final schRepo = ScheduleAuditRepo(),
          sch = ScheduleReadBloc(schRepo, ScheduleAuditRepo.scope);
      final projectRepo = project.FixtureProjectWire(),
          projectBloc = ProjectOrganizerReadBloc(
            projectRepo.repository,
            project.scope,
          );
      addTearDown(() async {
        await org.close();
        await orgRepo.close();
        await sch.close();
        await schRepo.close();
        await projectBloc.close();
        await projectRepo.close();
      });
      await tester.pumpWidget(
        RepositoryProvider.value(
          value: ProjectOrganizerFixtureAccess({
            'demo-project-library': projectBloc,
          }),
          child: MultiBlocProvider(
            providers: [
              BlocProvider.value(value: org),
              BlocProvider.value(value: sch),
            ],
            child: FamiliarApp(repository: DemoChatRepository()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      expect(org.state.collections, isEmpty);
      expect(sch.state.collections, isEmpty);
      expect(projectRepo.calls, isEmpty);
      expect(orgRepo.requests, isEmpty);
      expect(schRepo.calls, 0);
      await tap(tester, 'nav:profile');
      await tap(tester, 'authProfileSignOut');
      expect(org.state.revoked, true);
      expect(sch.state.revoked, true);
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await tap(tester, 'nav:profile');
      // All three fixture providers are now fenced before any route visit.
      await tap(tester, 'profileOrganizer');
      expect(key('organizerReadError'), findsOneWidget);
      expect(key('organizerReadItem:G1'), findsNothing);
      await tap(tester, 'organizerReadRefresh');
      expect(orgRepo.requests, isEmpty);
      await tester.tap(find.byTooltip('Back').first);
      await tester.pumpAndSettle();
      await tap(tester, 'profileSchedule');
      expect(key('scheduleReadRevoked'), findsOneWidget);
      expect(find.text('Unopened schedule synthetic'), findsNothing);
      await tap(tester, 'scheduleReadRefresh');
      expect(schRepo.calls, 0);
      await tester.tap(find.byTooltip('Back').first);
      await tester.pumpAndSettle();
      // Project map binds at workspace visibility and denies even an unopened scope.
      await tap(tester, 'nav:chat');
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-library');
      await tap(tester, 'projectOpenOrganizer');
      expect(key('projectOrganizerRevoked'), findsOneWidget);
      expect(projectRepo.calls, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
