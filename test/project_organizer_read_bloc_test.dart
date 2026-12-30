import 'dart:async';
import 'package:familiar/features/project_organizer/domain/project_organizer_read.dart';
import 'package:familiar/features/project_organizer/presentation/project_organizer_read_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/project_organizer_fixture_rows.dart';

void main() {
  late FixtureProjectWire f;
  late ProjectOrganizerReadBloc bloc;
  setUp(() {
    f = FixtureProjectWire();
    bloc = ProjectOrganizerReadBloc(f.repository, scope);
  });
  tearDown(() async {
    await bloc.close();
    await f.close();
  });
  test(
    'exact project groups and server assignee filtering; goal child, inherited task step',
    () async {
      await bloc.refresh();
      expect(
        bloc.state.collection(ProjectOrganizerKind.goal).items.single.id,
        goalId,
      );
      expect(
        bloc.state
            .collection(ProjectOrganizerKind.task)
            .items
            .map((i) => i.assignee),
        [ProjectOrganizerAssignee.assistant, ProjectOrganizerAssignee.user],
      );
      await bloc.loadDetail(goalKey);
      expect(bloc.state.details[goalKey]!.children.map((i) => i.id), [
        taskId,
        secondTaskId,
      ]);
      await bloc.setAssignee(
        ProjectOrganizerKind.task,
        ProjectOrganizerAssignee.assistant,
      );
      expect(f.calls.last.assignee, ProjectOrganizerAssignee.assistant);
      expect(
        bloc.state.collection(ProjectOrganizerKind.task).items.single.id,
        taskId,
      );
      await bloc.loadDetail(taskKey);
      final child = bloc.state.details[taskKey]!.children.single;
      expect(child.inheritedAssignee, ProjectOrganizerAssignee.assistant);
      expect(child.assignee, isNull);
    },
  );
  test(
    'progress can change under same business revision; accept fresh consistent detail snapshot',
    () async {
      await bloc.refresh();
      expect(bloc.state.find(goalKey)!.progress!.percent, 50);
      f.responder = (call) async {
        if (call.id == goalId) {
          return row(
            ProjectOrganizerKind.goal,
            goalId,
            overrides: {'progress': progress(done: 2)},
          );
        }
        if (call.parentId == goalId) {
          return page(call, [
            row(
              ProjectOrganizerKind.task,
              taskId,
              overrides: {'state': 'done'},
            ),
            row(ProjectOrganizerKind.task, secondTaskId),
          ]);
        }
        return f.respond(call);
      };
      await bloc.loadDetail(goalKey);
      expect(bloc.state.details[goalKey]!.stage, ProjectOrganizerStage.ready);
      expect(bloc.state.details[goalKey]!.item!.revision, 1);
      expect(bloc.state.find(goalKey)!.progress!.percent, 100);
    },
  );
  test(
    'cross-request child progress or inherited parent revision mismatch is stale, clears corresponding view',
    () async {
      await bloc.refresh();
      f.responder = (call) async => call.parentId == goalId
          ? page(call, [row(ProjectOrganizerKind.task, taskId)])
          : f.respond(call);
      await bloc.loadDetail(goalKey);
      expect(
        bloc.state.collection(ProjectOrganizerKind.goal).failure,
        ProjectOrganizerFailureKind.stale,
      );
      expect(bloc.state.collection(ProjectOrganizerKind.goal).items, isEmpty);
      expect(bloc.state.details[goalKey], isNull);
      f.responder = null;
      await bloc.refresh();
      f.responder = (call) async => call.parentId == taskId
          ? page(call, [
              row(
                ProjectOrganizerKind.subtask,
                stepId,
                overrides: {'parent_rev': 2},
              ),
            ])
          : f.respond(call);
      await bloc.loadDetail(taskKey);
      expect(
        bloc.state.collection(ProjectOrganizerKind.task).failure,
        ProjectOrganizerFailureKind.stale,
      );
      expect(bloc.state.details[taskKey], isNull);
    },
  );
  test(
    'filter change invalidates late detail even when same key is explicitly reopened',
    () async {
      await bloc.refresh();
      final old = Completer<Map<String, dynamic>>();
      f.responder = (call) => call.id == taskId ? old.future : f.respond(call);
      final waiting = bloc.loadDetail(taskKey);
      await pumpEventQueue();
      await bloc.setAssignee(
        ProjectOrganizerKind.task,
        ProjectOrganizerAssignee.assistant,
      );
      f.responder = null;
      await bloc.loadDetail(taskKey);
      expect(bloc.state.details[taskKey]!.children.single.id, stepId);
      old.complete(
        row(
          ProjectOrganizerKind.task,
          taskId,
          overrides: {'title': 'Obsolete synthetic detail'},
        ),
      );
      await waiting;
      expect(bloc.state.details[taskKey]!.item!.title, 'Duplicate task title');
    },
  );
  test(
    'bound route disposal prevents background refresh; same session reopens, foreign session permanently denied',
    () async {
      expect(bloc.bindAppSession('app-one'), true);
      await bloc.refresh();
      await bloc.loadDetail(goalKey);
      expect(bloc.state.details, isNotEmpty);
      bloc.clearVisible();
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
      final count = f.calls.length;
      await bloc.refresh();
      expect(f.calls.length, count);
      expect(bloc.bindAppSession('app-one'), true);
      await bloc.refresh();
      expect(bloc.state.find(goalKey), isNotNull);
      bloc.clearVisible();
      expect(bloc.bindAppSession('app-two'), false);
      await bloc.refresh();
      expect(bloc.state.revoked, true);
      expect(bloc.state.collections, isEmpty);
      expect(bloc.bindAppSession('app-one'), false);
    },
  );
  test(
    'scope loss while concurrent lists pending clears both; late child/detail responses dropped on close',
    () async {
      final pending = <ProjectOrganizerKind, Completer<Map<String, dynamic>>>{};
      f.responder = (call) {
        final c = Completer<Map<String, dynamic>>();
        pending[call.kind] = c;
        return c.future;
      };
      expect(bloc.bindAppSession('app-one'), true);
      final waiting = bloc.refresh();
      await pumpEventQueue();
      f.expire();
      for (final call in f.calls) {
        pending[call.kind]!.complete(
          page(call, [
            row(
              call.kind,
              call.kind == ProjectOrganizerKind.goal ? goalId : taskId,
            ),
          ]),
        );
      }
      await waiting;
      expect(bloc.state.revoked, true);
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
    },
  );
  test(
    'late child read cannot rehydrate route after disposal; independent new grant failure stays denied',
    () async {
      expect(bloc.bindAppSession('app-one'), true);
      await bloc.refresh();
      final child = Completer<Map<String, dynamic>>();
      f.responder = (call) =>
          call.parentId == goalId ? child.future : f.respond(call);
      final waiting = bloc.loadDetail(goalKey);
      await pumpEventQueue();
      final call = f.calls.last;
      expect(call.parentId, goalId);
      bloc.clearVisible();
      child.complete(
        page(call, [
          row(ProjectOrganizerKind.task, taskId),
          row(ProjectOrganizerKind.task, secondTaskId),
        ]),
      );
      await waiting;
      expect(bloc.state.details, isEmpty);
      f.responder = null;
      expect(bloc.bindAppSession('app-one'), true);
      await bloc.refresh();
      f.denied = true;
      await bloc.refresh();
      expect(bloc.state.revoked, true);
      expect(bloc.state.collections, isEmpty);
    },
  );
  test(
    'explicit local mapping cannot alias one Core project to two demo projects',
    () {
      final access = ProjectOrganizerFixtureAccess({
        'demo-project-library': bloc,
      });
      expect(access.forProject('demo-project-library'), same(bloc));
      expect(access.forProject('demo-project-studio'), isNull);
      expect(
        () => ProjectOrganizerFixtureAccess({'library': bloc, 'studio': bloc}),
        throwsArgumentError,
      );
    },
  );
  test(
    'bounded collection pagination retains lexical unique IDs across pages',
    () async {
      final all = [
        for (var i = 1; i <= 21; i++)
          row(ProjectOrganizerKind.task, i.toRadixString(16).padLeft(32, '0')),
      ];
      f.responder = (call) async {
        if (call.kind != ProjectOrganizerKind.task ||
            call.parentId != null ||
            call.id != null) {
          return f.respond(call);
        }
        final remaining = all
            .where(
              (item) =>
                  call.cursor == null ||
                  (item['id'] as String).compareTo(call.cursor!) > 0,
            )
            .toList();
        final visible = remaining.take(call.limit).toList();
        return page(
          call,
          visible,
          next: remaining.length > call.limit
              ? visible.last['id'] as String
              : null,
        );
      };
      await bloc.refresh();
      final first = bloc.state.collection(ProjectOrganizerKind.task);
      expect(first.items.length, 20);
      expect(first.nextCursor, first.items.last.id);
      await bloc.more(ProjectOrganizerKind.task);
      final complete = bloc.state.collection(ProjectOrganizerKind.task);
      expect(complete.items.length, 21);
      expect(complete.items.map((row) => row.id).toSet().length, 21);
      expect(complete.nextCursor, isNull);
      expect(f.calls.last.cursor, first.nextCursor);
    },
  );
}
