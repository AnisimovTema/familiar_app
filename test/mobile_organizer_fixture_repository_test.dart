import 'dart:async';

import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/organizer/data/mobile_organizer_fixture_repository.dart';
import 'package:familiar/features/organizer/domain/organizer_read.dart';
import 'package:flutter_test/flutter_test.dart';

const personal = OrganizerReadScope.personal();
const project = OrganizerReadScope.project('1');
const date = '2026-12-30 10:00:00';
const grant = {
  'scope': 'personal',
  'read': true,
  'assignment_supported': false,
  'project_supported': false,
};
Matcher failure(OrganizerReadFailureKind kind) =>
    isA<OrganizerReadFailure>().having((e) => e.kind, 'kind', kind);
Map<String, dynamic> progress({
  int todo = 1,
  int doing = 0,
  int blocked = 0,
  int done = 1,
  int cancelled = 1,
  num percent = 50.0,
}) => {
  'todo': todo,
  'doing': doing,
  'blocked': blocked,
  'done': done,
  'cancelled': cancelled,
  'total': todo + doing + blocked + done + cancelled,
  'included': todo + doing + blocked + done,
  'percent': percent,
};
Map<String, dynamic> row(
  OrganizerReadKind kind,
  int id, {
  bool detail = false,
  int? goalId,
  String? dueDate,
  String state = 'todo',
}) => {
  'id': id,
  'ref': '${kind == OrganizerReadKind.task ? 'T' : 'G'}$id',
  'title': 'Fixture title',
  'state': kind == OrganizerReadKind.goal ? 'active' : state,
  'rev': 1,
  'created_at': date,
  'updated_at': date,
  'progress': progress(),
  if (kind == OrganizerReadKind.task) ...{
    'goal_id': goalId,
    'due_date': dueDate,
    if (detail) ...{'note': 'Exact note', 'next_step': 'Exact step'},
  },
  if (kind == OrganizerReadKind.goal && detail) 'criterion': 'Exact criterion',
};
Map<String, dynamic> subtask(int id, int parent) => {
  'id': id,
  'ref': 'ST$id',
  'title': 'Step',
  'state': 'todo',
  'rev': 1,
  'created_at': date,
  'updated_at': date,
  'task_id': parent,
};
Map<String, dynamic> page(
  OrganizerFixtureCall call,
  List<Map<String, dynamic>> items, {
  int? next,
  bool child = false,
}) => {
  'items': items,
  'limit': call.limit,
  'has_more': next != null,
  'next_cursor': next,
  if (child) ...{
    'parent_id': call.id,
    'parent_rev': 1,
    'parent_state': call.kind == OrganizerReadKind.goal ? 'active' : 'todo',
    'progress': progress(),
  },
};

class Fixture {
  Fixture(OrganizerFixtureWire wire) {
    repo = MobileOrganizerFixtureRepository(
      grant: OrganizerFixtureGrant.fromFixtureMetadata(grant),
      wire: (call) {
        calls.add(call);
        return wire(call);
      },
      sessionCurrent: () => active,
      sessionInvalidations: invalidations.stream,
    );
  }
  final calls = <OrganizerFixtureCall>[];
  final invalidations = StreamController<void>.broadcast(sync: true);
  bool active = true;
  late final MobileOrganizerFixtureRepository repo;
  Future<void> close() async {
    await repo.dispose();
    await invalidations.close();
  }
}

void main() {
  test(
    'closed personal read route vocabulary and explicit grant, no arbitrary route',
    () {
      expect(
        () => OrganizerFixtureGrant.fromFixtureMetadata({
          ...grant,
          'assignment_supported': true,
        }),
        throwsA(failure(OrganizerReadFailureKind.invalidScope)),
      );
      final list = OrganizerFixtureCall(
        scope: personal,
        kind: OrganizerReadKind.task,
        route: OrganizerFixtureRoute.list,
        cursor: 42,
      );
      expect(list.path, ['organizer', 'personal', 'tasks']);
      expect(list.params, {'state': 'all', 'limit': '20', 'before': '42'});
      final goalChildren = OrganizerFixtureCall(
        scope: personal,
        kind: OrganizerReadKind.goal,
        route: OrganizerFixtureRoute.children,
        id: 3,
        cursor: 2,
      );
      expect(goalChildren.path, [
        'organizer',
        'personal',
        'goals',
        '3',
        'tasks',
      ]);
      expect(goalChildren.params!['before'], '2');
      final subtasks = OrganizerFixtureCall(
        scope: personal,
        kind: OrganizerReadKind.task,
        route: OrganizerFixtureRoute.children,
        id: 3,
        cursor: 2,
      );
      expect(subtasks.path, [
        'organizer',
        'personal',
        'tasks',
        '3',
        'subtasks',
      ]);
      expect(subtasks.params!['after'], '2');
      final subtask = OrganizerFixtureCall(
        scope: personal,
        kind: OrganizerReadKind.task,
        route: OrganizerFixtureRoute.subtaskDetail,
        id: 3,
        subtaskId: 1,
      );
      expect(subtask.path, [
        'organizer',
        'personal',
        'tasks',
        '3',
        'subtasks',
        '1',
      ]);
      expect(subtask.params, isNull);
      expect(
        () => OrganizerFixtureCall(
          scope: project,
          kind: OrganizerReadKind.task,
          route: OrganizerFixtureRoute.list,
        ),
        throwsA(failure(OrganizerReadFailureKind.invalidScope)),
      );
      expect(
        () => OrganizerFixtureCall(
          scope: personal,
          kind: OrganizerReadKind.goal,
          route: OrganizerFixtureRoute.subtaskDetail,
          id: 3,
          subtaskId: 1,
        ),
        throwsA(failure(OrganizerReadFailureKind.malformed)),
      );
      expect(
        () => OrganizerFixtureCall(
          scope: personal,
          kind: OrganizerReadKind.task,
          route: OrganizerFixtureRoute.detail,
          id: 0,
        ),
        throwsA(failure(OrganizerReadFailureKind.malformed)),
      );
    },
  );
  test(
    'literal title, stored due, exact detail and flat counts with cancelled excluded',
    () async {
      final fixture = Fixture(
        (call) async => row(
          OrganizerReadKind.task,
          3,
          detail: true,
          goalId: 2,
          dueDate: '2026-12-31',
        ),
      );
      addTearDown(fixture.close);
      final result = await fixture.repo.detail(personal, (
        kind: OrganizerReadKind.task,
        id: 3,
      ));
      expect(result.title, 'Fixture title');
      expect(result.dueDate, DateTime.utc(2026, 12, 31));
      expect(result.createdAt, DateTime.utc(2026, 12, 30, 10));
      expect(result.goalId, 2);
      expect(result.note, 'Exact note');
      expect(result.nextStep, 'Exact step');
      expect(result.progress.ratio, .5);
      expect(result.progress.cancelled, 1);
      expect(result.progress.percent, 50);
    },
  );
  test(
    'wrong kind/ref, unknown assignee field, invalid progress/date reject rather than infer',
    () async {
      for (final value in [
        {...row(OrganizerReadKind.task, 3), 'ref': 'G3'},
        {...row(OrganizerReadKind.task, 3), 'assignee': 'owner'},
        {...row(OrganizerReadKind.task, 3), 'state': 'active'},
        {...row(OrganizerReadKind.task, 3), 'progress': progress(percent: 75)},
        {
          ...row(OrganizerReadKind.task, 3),
          'progress': {'counts': progress()},
        },
        {...row(OrganizerReadKind.task, 3), 'due_date': '2026-02-31'},
        {
          ...row(OrganizerReadKind.task, 3),
          'updated_at': '2026-12-30 25:00:00',
        },
      ]) {
        final fixture = Fixture((call) async => page(call, [value]));
        try {
          await expectLater(
            fixture.repo.load(
              personal,
              OrganizerReadKind.task,
              cursor: null,
              limit: 20,
            ),
            throwsA(failure(OrganizerReadFailureKind.malformed)),
          );
        } finally {
          await fixture.close();
        }
      }
    },
  );
  test(
    'strict descending keyset, malformed cursor and duplicates denied',
    () async {
      for (final mode in ['ascending', 'duplicate', 'cursor', 'out-of-bound']) {
        final fixture = Fixture((call) async {
          final ids = switch (mode) {
            'ascending' => [1, 2],
            'duplicate' => [2, 2],
            'cursor' => [2, 1],
            _ => [4, 3],
          };
          return page(call, [
            for (final id in ids) row(OrganizerReadKind.task, id),
          ], next: mode == 'cursor' ? 99 : null);
        });
        try {
          await expectLater(
            fixture.repo.load(
              personal,
              OrganizerReadKind.task,
              cursor: 3,
              limit: 2,
            ),
            throwsA(failure(OrganizerReadFailureKind.malformed)),
          );
        } finally {
          await fixture.close();
        }
      }
    },
  );
  test(
    'parent-specific task/subtask relation checked, wrong parent details never rendered',
    () async {
      final fixture = Fixture((call) async {
        if (call.kind == OrganizerReadKind.goal) {
          return page(call, [
            row(OrganizerReadKind.task, 2, goalId: 99),
          ], child: true);
        }
        if (call.route == OrganizerFixtureRoute.subtaskDetail) {
          return subtask(2, 99);
        }
        return page(call, [subtask(2, 99)], child: true);
      });
      addTearDown(fixture.close);
      await expectLater(
        fixture.repo.children(
          personal,
          (kind: OrganizerReadKind.goal, id: 3),
          cursor: null,
          limit: 20,
        ),
        throwsA(failure(OrganizerReadFailureKind.malformed)),
      );
      await expectLater(
        fixture.repo.children(
          personal,
          (kind: OrganizerReadKind.task, id: 3),
          cursor: null,
          limit: 20,
        ),
        throwsA(failure(OrganizerReadFailureKind.malformed)),
      );
      await expectLater(
        fixture.repo.subtaskDetail(personal, 3, 2),
        throwsA(failure(OrganizerReadFailureKind.malformed)),
      );
    },
  );
  test(
    'project denied before request; missing detail rechecks personal grant, revoke clears scope',
    () async {
      var revoked = false;
      final fixture = Fixture((call) async {
        if (revoked || call.route == OrganizerFixtureRoute.detail) {
          throw const PairingFailure(PairingFailureKind.notFound);
        }
        return page(call, []);
      });
      addTearDown(fixture.close);
      await expectLater(
        fixture.repo.load(
          project,
          OrganizerReadKind.task,
          cursor: null,
          limit: 20,
        ),
        throwsA(failure(OrganizerReadFailureKind.invalidScope)),
      );
      expect(fixture.calls, isEmpty);
      await expectLater(
        fixture.repo.detail(personal, (kind: OrganizerReadKind.task, id: 3)),
        throwsA(failure(OrganizerReadFailureKind.notFound)),
      );
      expect(fixture.calls.map((c) => c.route), [
        OrganizerFixtureRoute.detail,
        OrganizerFixtureRoute.list,
      ]);
      expect(fixture.calls.last.limit, 1);
      expect(fixture.repo.scopeStamp(personal), isNotNull);
      revoked = true;
      final invalid = fixture.repo.invalidatedScopes.first;
      await expectLater(
        fixture.repo.detail(personal, (kind: OrganizerReadKind.task, id: 3)),
        throwsA(failure(OrganizerReadFailureKind.revoked)),
      );
      expect(await invalid, personal);
      expect(fixture.repo.scopeStamp(personal), isNull);
    },
  );
  test(
    'session revocation drops late data; no unauthorized stale result',
    () async {
      final result = Completer<Map<String, dynamic>>();
      final fixture = Fixture((_) => result.future);
      addTearDown(fixture.close);
      final pending = fixture.repo.load(
        personal,
        OrganizerReadKind.task,
        cursor: null,
        limit: 20,
      );
      final assertion = expectLater(
        pending,
        throwsA(failure(OrganizerReadFailureKind.revoked)),
      );
      fixture.active = false;
      fixture.invalidations.add(null);
      result.complete(
        page(fixture.calls.single, [row(OrganizerReadKind.task, 3)]),
      );
      await assertion;
      expect(fixture.repo.scopeStamp(personal), isNull);
    },
  );
}
