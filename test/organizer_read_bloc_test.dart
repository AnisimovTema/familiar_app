import 'dart:async';

import 'package:familiar/features/organizer/domain/organizer_read.dart';
import 'package:familiar/features/organizer/presentation/organizer_read_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

const personal = OrganizerReadScope.personal();
const project = OrganizerReadScope.project('1');
const progress = OrganizerReadProgress(
  todo: 1,
  doing: 0,
  blocked: 0,
  done: 1,
  cancelled: 1,
  total: 3,
  included: 2,
  percent: 50,
);
const emptyProgress = OrganizerReadProgress(
  todo: 0,
  doing: 0,
  blocked: 0,
  done: 0,
  cancelled: 0,
  total: 0,
  included: 0,
  percent: 0,
);
final at = DateTime.utc(2026, 12, 30, 8);
OrganizerReadItem item(
  OrganizerReadKind kind,
  int id, {
  OrganizerReadScope scope = personal,
  int revision = 1,
  OrganizerReadProgress counts = progress,
  String? note,
}) => OrganizerReadItem(
  scope: scope,
  id: id,
  kind: kind,
  ref: '${kind == OrganizerReadKind.goal ? 'G' : 'T'}$id',
  title: 'Fixture $id',
  status: kind == OrganizerReadKind.goal
      ? OrganizerReadStatus.active
      : OrganizerReadStatus.todo,
  revision: revision,
  createdAt: at,
  updatedAt: at,
  progress: counts,
  note: note,
);

class FakeOrganizerRead implements OrganizerReadRepository {
  final changes = StreamController<OrganizerReadScope>.broadcast(sync: true);
  Object? stamp = Object();
  bool delay = false,
      foreignData = false,
      staleParent = false,
      invalidPage = false;
  final requests =
      <
        ({
          OrganizerReadKind kind,
          int? cursor,
          int limit,
          Completer<OrganizerReadPage> completer,
        })
      >[];
  final details = <OrganizerReadKey>[];
  @override
  bool get ownershipAvailable => false;
  @override
  Object? scopeStamp(OrganizerReadScope scope) =>
      scope == personal ? stamp : null;
  @override
  Stream<OrganizerReadScope> get invalidatedScopes => changes.stream;
  void revoke() {
    stamp = null;
    changes.add(personal);
  }

  @override
  Future<OrganizerReadPage> load(
    OrganizerReadScope scope,
    OrganizerReadKind kind, {
    OrganizerReadOwner? ownerFilter,
    required int? cursor,
    required int limit,
  }) async {
    if (delay) {
      final c = Completer<OrganizerReadPage>();
      requests.add((kind: kind, cursor: cursor, limit: limit, completer: c));
      return c.future;
    }
    final max = kind == OrganizerReadKind.goal ? 1 : 24,
        before = cursor ?? (max + 1);
    final rows = [
      for (var id = before - 1; id >= 1 && id >= before - limit; id--)
        item(kind, id, scope: foreignData ? project : scope),
    ];
    final next = rows.isNotEmpty && rows.last.id > 1 ? rows.last.id : null;
    return OrganizerReadPage(
      scope: scope,
      kind: kind,
      cursor: cursor,
      limit: limit,
      hasMore: next != null,
      nextCursor: invalidPage ? 999 : next,
      items: rows,
    );
  }

  @override
  Future<OrganizerReadItem> detail(
    OrganizerReadScope scope,
    OrganizerReadKey key,
  ) async {
    details.add(key);
    return item(key.kind, key.id, note: 'Verified fixture detail');
  }

  @override
  Future<OrganizerReadChildrenPage> children(
    OrganizerReadScope scope,
    OrganizerReadKey key, {
    required int? cursor,
    required int limit,
  }) async {
    final ids = key.kind == OrganizerReadKind.goal ? [3, 2, 1] : [1, 2, 3];
    return OrganizerReadChildrenPage(
      scope: scope,
      parent: key,
      parentRevision: staleParent ? 2 : 1,
      parentState: key.kind == OrganizerReadKind.goal
          ? OrganizerReadStatus.active
          : OrganizerReadStatus.todo,
      progress: progress,
      cursor: cursor,
      nextCursor: null,
      limit: limit,
      hasMore: false,
      items: [
        for (var i = 0; i < ids.length; i++)
          OrganizerReadChild(
            id: ids[i],
            ref: '${key.kind == OrganizerReadKind.goal ? 'T' : 'ST'}${ids[i]}',
            title: 'Child ${ids[i]}',
            status: [
              OrganizerReadStatus.todo,
              OrganizerReadStatus.done,
              OrganizerReadStatus.cancelled,
            ][i],
            revision: 1,
          ),
      ],
    );
  }

  Future<void> close() => changes.close();
}

void main() {
  test(
    'personal scope lists goals and tasks independently, exact keyset paging',
    () async {
      final repo = FakeOrganizerRead(),
          bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await bloc.refresh();
      expect(bloc.state.collection(OrganizerReadKind.goal).items, hasLength(1));
      expect(
        bloc.state.collection(OrganizerReadKind.task).items,
        hasLength(20),
      );
      expect(bloc.state.collection(OrganizerReadKind.task).nextCursor, 5);
      await bloc.more(OrganizerReadKind.task);
      final rows = bloc.state.collection(OrganizerReadKind.task).items;
      expect(rows, hasLength(24));
      expect(rows.map((i) => i.id).toSet(), hasLength(24));
      expect(bloc.state.collection(OrganizerReadKind.task).hasMore, false);
      expect(bloc.state.collection(OrganizerReadKind.goal).items, hasLength(1));
    },
  );
  test(
    'goal and task child states prove separate progress, stale parent suppresses details',
    () async {
      final repo = FakeOrganizerRead(),
          bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await bloc.refresh();
      const goal = (kind: OrganizerReadKind.goal, id: 1),
          task = (kind: OrganizerReadKind.task, id: 24);
      await bloc.loadDetail(goal);
      expect(bloc.state.details[goal]!.children.map((i) => i.ref), [
        'T3',
        'T2',
        'T1',
      ]);
      expect(bloc.state.details[goal]!.item!.progress.ratio, .5);
      await bloc.loadDetail(task);
      expect(bloc.state.details[task]!.children.map((i) => i.ref), [
        'ST1',
        'ST2',
        'ST3',
      ]);
      repo.staleParent = true;
      await bloc.loadDetail(task);
      expect(
        bloc.state.collection(OrganizerReadKind.task).stage,
        OrganizerReadStage.error,
      );
      expect(
        bloc.state.collection(OrganizerReadKind.task).failure,
        OrganizerReadFailureKind.stale,
      );
      expect(bloc.state.details[task], isNull);
    },
  );
  test(
    'malformed/foreign rows and invalid next cursor clear data rather than display stale',
    () async {
      final repo = FakeOrganizerRead(),
          bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await bloc.refresh();
      repo.foreignData = true;
      await bloc.refresh();
      expect(bloc.state.collection(OrganizerReadKind.goal).items, isEmpty);
      expect(
        bloc.state.collection(OrganizerReadKind.task).stage,
        OrganizerReadStage.error,
      );
      repo.foreignData = false;
      repo.invalidPage = true;
      await bloc.refresh();
      expect(bloc.state.collection(OrganizerReadKind.task).items, isEmpty);
    },
  );
  test(
    'project scope denied without wire and revocation suppresses all late reads',
    () async {
      final repo = FakeOrganizerRead()..delay = true,
          foreign = OrganizerReadBloc(repo, project);
      addTearDown(foreign.close);
      await foreign.refresh();
      expect(foreign.state.revoked, true);
      expect(repo.requests, isEmpty);
      final bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      final refreshing = bloc.refresh();
      await pumpEventQueue();
      expect(repo.requests, hasLength(2));
      repo.revoke();
      for (final r in repo.requests) {
        r.completer.complete(
          OrganizerReadPage(
            scope: personal,
            kind: r.kind,
            cursor: r.cursor,
            limit: r.limit,
            hasMore: false,
            nextCursor: null,
            items: [item(r.kind, 1)],
          ),
        );
      }
      await refreshing;
      expect(bloc.state.revoked, true);
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
    },
  );
  test('refresh supersedes both older collection replies', () async {
    final repo = FakeOrganizerRead()..delay = true,
        bloc = OrganizerReadBloc(repo, personal);
    addTearDown(() async {
      await bloc.close();
      await repo.close();
    });
    final old = bloc.refresh(), fresh = bloc.refresh();
    await pumpEventQueue();
    expect(repo.requests, hasLength(4));
    for (final r in repo.requests.skip(2)) {
      r.completer.complete(
        OrganizerReadPage(
          scope: personal,
          kind: r.kind,
          cursor: null,
          limit: 20,
          hasMore: false,
          nextCursor: null,
          items: [item(r.kind, 2)],
        ),
      );
    }
    await fresh;
    for (final r in repo.requests.take(2)) {
      r.completer.complete(
        OrganizerReadPage(
          scope: personal,
          kind: r.kind,
          cursor: null,
          limit: 20,
          hasMore: false,
          nextCursor: null,
          items: [item(r.kind, 1)],
        ),
      );
    }
    await old;
    expect(bloc.state.collection(OrganizerReadKind.task).items.single.id, 2);
  });
}
