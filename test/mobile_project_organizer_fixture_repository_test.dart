import 'dart:async';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/project_organizer/data/mobile_project_organizer_fixture_repository.dart';
import 'package:familiar/features/project_organizer/domain/project_organizer_read.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/project_organizer_fixture_rows.dart';

Matcher failure(ProjectOrganizerFailureKind kind) =>
    isA<ProjectOrganizerFailure>().having((e) => e.kind, 'kind', kind);
void main() {
  late FixtureProjectWire f;
  setUp(() => f = FixtureProjectWire());
  tearDown(() => f.close());
  test(
    'closed project target, route and query vocabulary rejects aliases, legacy and root subtask',
    () async {
      expect(
        () => ProjectOrganizerFixtureTarget.fromFixtureMetadata({
          'project_id': 101,
          'capability': 'project.organizer.read',
          'read': true,
          'write': true,
          'grant_after_exchange': true,
        }),
        throwsA(failure(ProjectOrganizerFailureKind.invalidScope)),
      );
      expect(
        () => ProjectOrganizerFixtureTarget.fromFixtureMetadata({
          'project_id': 101.0,
          'capability': 'project.organizer.read',
          'read': true,
          'write': false,
          'grant_after_exchange': true,
        }),
        throwsA(failure(ProjectOrganizerFailureKind.invalidScope)),
      );
      for (final create in <void Function()>[
        () => ProjectOrganizerFixtureCall(
          scope: scope,
          kind: ProjectOrganizerKind.subtask,
        ),
        () => ProjectOrganizerFixtureCall(
          scope: scope,
          kind: ProjectOrganizerKind.goal,
          parentId: goalId,
        ),
        () => ProjectOrganizerFixtureCall(
          scope: scope,
          kind: ProjectOrganizerKind.task,
          id: taskId,
          parentId: goalId,
        ),
        () => ProjectOrganizerFixtureCall(
          scope: scope,
          kind: ProjectOrganizerKind.task,
          id: '../$taskId',
        ),
        () => ProjectOrganizerFixtureCall(
          scope: scope,
          kind: ProjectOrganizerKind.task,
          cursor: 'A0000000000000000000000000000000',
        ),
        () => ProjectOrganizerFixtureCall(
          scope: scope,
          kind: ProjectOrganizerKind.goal,
          status: ProjectOrganizerStatus.todo,
        ),
        () => ProjectOrganizerFixtureCall(
          scope: scope,
          kind: ProjectOrganizerKind.subtask,
          parentId: taskId,
          assignee: ProjectOrganizerAssignee.user,
        ),
        () => ProjectOrganizerFixtureCall(
          scope: scope,
          kind: ProjectOrganizerKind.goal,
          id: goalId,
          cursor: goalId,
        ),
      ]) {
        expect(create, throwsA(failure(ProjectOrganizerFailureKind.malformed)));
      }
      final call = ProjectOrganizerFixtureCall(
        scope: scope,
        kind: ProjectOrganizerKind.task,
        parentId: goalId,
        cursor: taskId,
        limit: 1,
        assignee: ProjectOrganizerAssignee.user,
        status: ProjectOrganizerStatus.done,
      );
      expect(call.path, [
        'project-organizer',
        'projects',
        '101',
        'goals',
        goalId,
        'tasks',
      ]);
      expect(call.params, {
        'limit': '1',
        'state': 'done',
        'assignee': 'user',
        'cursor': taskId,
      });
      final detail = ProjectOrganizerFixtureCall(
        scope: scope,
        kind: ProjectOrganizerKind.subtask,
        parentId: taskId,
        id: stepId,
      );
      expect(detail.path, [
        'project-organizer',
        'projects',
        '101',
        'tasks',
        taskId,
        'subtasks',
        stepId,
      ]);
      expect(detail.params, isNull);
    },
  );
  test(
    'exact lexical pages, explicit assignee independent of creator, parent links and flat snapshot progress',
    () async {
      final first = await f.repository.load(
        scope,
        ProjectOrganizerKind.task,
        limit: 1,
      );
      expect(first.items.single.id, taskId);
      expect(first.nextCursor, taskId);
      final next = await f.repository.load(
        scope,
        ProjectOrganizerKind.task,
        limit: 1,
        cursor: first.nextCursor,
      );
      expect(next.items.single.id, secondTaskId);
      expect(next.nextCursor, isNull);
      expect(first.items.single.title, next.items.single.title);
      final assistant = (await f.repository.load(
        scope,
        ProjectOrganizerKind.task,
        limit: 20,
        assignee: ProjectOrganizerAssignee.assistant,
        status: ProjectOrganizerStatus.todo,
      )).items.single;
      expect(assistant.assignee, ProjectOrganizerAssignee.assistant);
      expect(assistant.creator, 'owner-local');
      expect(assistant.progress!.ratio, 1);
      expect(assistant.goalId, goalId);
      final goal = await f.repository.detail(scope, goalKey);
      expect(goal.progress!.percent, 50);
      final child = (await f.repository.load(
        scope,
        ProjectOrganizerKind.subtask,
        parentId: taskId,
        limit: 20,
      )).items.single;
      expect(child.taskId, taskId);
      expect(child.assignee, isNull);
      expect(child.progress, isNull);
      expect(child.inheritedAssignee, assistant.assignee);
      expect(child.parentRevision, assistant.revision);
      final step = await f.repository.detail(scope, (
        kind: ProjectOrganizerKind.subtask,
        id: stepId,
      ), parentId: taskId);
      expect(step.key, child.key);
    },
  );
  test(
    'reject malformed scope, legacy refs, creator inference, nested counts, timestamps and fields',
    () async {
      final invalid = [
        {'project_id': 102},
        {'project_id': 101.0},
        {'kind': 'goal'},
        {'scope': 'personal'},
        {'capability': 'chat.read'},
        {'ref': 'T1'},
        {'creator': 'assistant'},
        {'assignee': 'unknown'},
        {'created_at': '2026-02-30T08:00:00.000000+00:00'},
        {'updated_at': '2025-12-30T08:00:00.000000+00:00'},
        {'state': 'active'},
        {'deadline_date': '2026-12-31'},
        {
          'progress': {
            'counts': {'todo': 1},
            'total': 1,
            'included': 1,
            'percent': 0,
          },
        },
        {
          'progress': {...progress(done: 1), 'percent': 99.0},
        },
        {
          'progress': {...progress(done: 1), 'cancelled': -1},
        },
      ];
      for (final override in invalid) {
        f.responder = (call) async => page(call, [
          row(ProjectOrganizerKind.task, taskId, overrides: override),
        ]);
        await expectLater(
          f.repository.load(scope, ProjectOrganizerKind.task, limit: 20),
          throwsA(failure(ProjectOrganizerFailureKind.malformed)),
        );
      }
      f.responder = (call) async => page(call, [
        row(
          ProjectOrganizerKind.subtask,
          stepId,
          overrides: {'assignee': 'assistant'},
        ),
      ]);
      await expectLater(
        f.repository.load(
          scope,
          ProjectOrganizerKind.subtask,
          parentId: taskId,
          limit: 20,
        ),
        throwsA(failure(ProjectOrganizerFailureKind.malformed)),
      );
    },
  );
  test(
    'reject reverse/duplicate keysets, false cursor, wrong parent and async filter mismatch',
    () async {
      for (final invalid in [
        [
          row(ProjectOrganizerKind.task, secondTaskId),
          row(ProjectOrganizerKind.task, taskId),
        ],
        [
          row(ProjectOrganizerKind.task, taskId),
          row(ProjectOrganizerKind.task, taskId),
        ],
      ]) {
        f.responder = (call) async => page(call, invalid);
        await expectLater(
          f.repository.load(scope, ProjectOrganizerKind.task, limit: 20),
          throwsA(failure(ProjectOrganizerFailureKind.malformed)),
        );
      }
      f.responder = (call) async => page(call, [
        row(ProjectOrganizerKind.task, taskId),
      ], next: secondTaskId);
      await expectLater(
        f.repository.load(scope, ProjectOrganizerKind.task, limit: 1),
        throwsA(failure(ProjectOrganizerFailureKind.malformed)),
      );
      f.responder = (call) async => page(call, [
        row(
          ProjectOrganizerKind.task,
          taskId,
          overrides: {'goal_id': foreignId},
        ),
      ]);
      await expectLater(
        f.repository.load(
          scope,
          ProjectOrganizerKind.task,
          parentId: goalId,
          limit: 20,
        ),
        throwsA(failure(ProjectOrganizerFailureKind.malformed)),
      );
      f.responder = (call) async =>
          page(call, [row(ProjectOrganizerKind.task, taskId)]);
      await expectLater(
        f.repository.load(
          scope,
          ProjectOrganizerKind.task,
          limit: 20,
          assignee: ProjectOrganizerAssignee.user,
        ),
        throwsA(failure(ProjectOrganizerFailureKind.malformed)),
      );
      f.responder = (call) async => {...page(call, []), 'limit': 20.0};
      await expectLater(
        f.repository.load(scope, ProjectOrganizerKind.task, limit: 20),
        throwsA(failure(ProjectOrganizerFailureKind.malformed)),
      );
      f.responder = (call) async =>
          row(ProjectOrganizerKind.task, secondTaskId);
      await expectLater(
        f.repository.detail(scope, taskKey),
        throwsA(failure(ProjectOrganizerFailureKind.malformed)),
      );
    },
  );
  test(
    'foreign scope never wires; detail 404 checks only exact collection; grant revoke closes target permanently',
    () async {
      await expectLater(
        f.repository.load(foreignScope, ProjectOrganizerKind.goal, limit: 20),
        throwsA(failure(ProjectOrganizerFailureKind.invalidScope)),
      );
      expect(f.calls, isEmpty);
      await expectLater(
        f.repository.detail(scope, (
          kind: ProjectOrganizerKind.goal,
          id: foreignId,
        )),
        throwsA(failure(ProjectOrganizerFailureKind.notFound)),
      );
      expect(f.calls.length, 2);
      expect(f.calls.every((call) => call.scope == scope), true);
      expect(f.repository.scopeStamp(scope), isNotNull);
      f.denied = true;
      await expectLater(
        f.repository.detail(scope, goalKey),
        throwsA(failure(ProjectOrganizerFailureKind.revoked)),
      );
      expect(f.repository.scopeStamp(scope), isNull);
      f.denied = false;
      await expectLater(
        f.repository.load(scope, ProjectOrganizerKind.goal, limit: 20),
        throwsA(failure(ProjectOrganizerFailureKind.invalidScope)),
      );
      expect(f.calls.length, 4);
    },
  );
  test(
    'typed errors no auto retry and late successful response cannot survive paired session invalidation',
    () async {
      f.responder = (_) async =>
          throw const PairingFailure(PairingFailureKind.timeout);
      await expectLater(
        f.repository.load(scope, ProjectOrganizerKind.goal, limit: 20),
        throwsA(failure(ProjectOrganizerFailureKind.timeout)),
      );
      expect(f.calls.length, 1);
      final pending = Completer<Map<String, dynamic>>();
      f.responder = (_) => pending.future;
      final waiting = f.repository.load(
        scope,
        ProjectOrganizerKind.goal,
        limit: 20,
      );
      f.expire();
      pending.complete(
        page(f.calls.last, [row(ProjectOrganizerKind.goal, goalId)]),
      );
      await expectLater(
        waiting,
        throwsA(failure(ProjectOrganizerFailureKind.revoked)),
      );
      expect(f.repository.scopeStamp(scope), isNull);
    },
  );
}
