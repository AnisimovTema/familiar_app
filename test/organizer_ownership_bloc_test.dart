import 'dart:async';

import 'package:familiar/features/organizer/domain/organizer_read.dart';
import 'package:familiar/features/organizer/presentation/organizer_read_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

const personal = OrganizerReadScope.personal();
const project = OrganizerReadScope.project('1');
final at = DateTime.utc(2026, 12, 30, 10);
const progress = OrganizerReadProgress(
  todo: 1,
  doing: 1,
  blocked: 0,
  done: 1,
  cancelled: 0,
  total: 3,
  included: 3,
  percent: 33.33,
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

OrganizerReadOwnership owned(
  OrganizerReadOwner owner, {
  int metadataRevision = 1,
  int sourceRecordRevision = 1,
  OrganizerReadScope scope = personal,
}) => owner == OrganizerReadOwner.unknown
    ? OrganizerReadOwnership(
        scope: scope,
        assignee: owner,
        metadataRevision: 0,
        provenance: OrganizerOwnershipProvenance.legacyUnclassified,
      )
    : OrganizerReadOwnership(
        scope: scope,
        assignee: owner,
        metadataRevision: metadataRevision,
        provenance: OrganizerOwnershipProvenance.ownerAdopted,
        classifiedBy: 'owner-local',
        classifiedAt: at,
        sourceRecordRevision: sourceRecordRevision,
      );

OrganizerReadItem item(
  OrganizerReadKind kind,
  int id,
  OrganizerReadOwner owner, {
  OrganizerReadOwnership? ownership,
  bool omitOwnership = false,
}) => OrganizerReadItem(
  scope: personal,
  id: id,
  kind: kind,
  ref: '${kind == OrganizerReadKind.task ? 'T' : 'G'}$id',
  title: kind == OrganizerReadKind.goal
      ? 'Owned goal'
      : 'Fixture ${owner.name} task',
  status: kind == OrganizerReadKind.goal
      ? OrganizerReadStatus.active
      : id == 3
      ? OrganizerReadStatus.done
      : id == 2
      ? OrganizerReadStatus.doing
      : OrganizerReadStatus.todo,
  revision: 2,
  createdAt: at,
  updatedAt: at,
  progress: kind == OrganizerReadKind.goal ? progress : emptyProgress,
  goalId: kind == OrganizerReadKind.task ? 1 : null,
  ownership: omitOwnership ? null : (ownership ?? owned(owner)),
);

class OwnershipFixture implements OrganizerReadRepository {
  final changes = StreamController<OrganizerReadScope>.broadcast(sync: true);
  Object? stamp = Object();
  bool wrongFilter = false,
      missingOwnership = false,
      changedMetadata = false,
      wrongParentOwnership = false;
  final filters = <OrganizerReadOwner?>[];
  final childrenRequests = <OrganizerReadKey>[];
  @override
  bool get ownershipAvailable => true;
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
    filters.add(ownerFilter);
    final records = kind == OrganizerReadKind.goal
        ? [item(kind, 1, OrganizerReadOwner.assistant)]
        : [
            item(kind, 3, OrganizerReadOwner.user),
            item(kind, 2, OrganizerReadOwner.assistant),
            item(
              kind,
              1,
              OrganizerReadOwner.unknown,
              omitOwnership: missingOwnership,
            ),
          ];
    final filtered = records
        .where(
          (r) =>
              (ownerFilter == null || wrongFilter || r.owner == ownerFilter) &&
              (cursor == null || r.id < cursor),
        )
        .toList();
    final selected = filtered.take(limit).toList(),
        more = filtered.length > limit;
    return OrganizerReadPage(
      scope: scope,
      kind: kind,
      ownerFilter: ownerFilter,
      cursor: cursor,
      limit: limit,
      nextCursor: more ? selected.last.id : null,
      hasMore: more,
      items: selected,
    );
  }

  @override
  Future<OrganizerReadItem> detail(
    OrganizerReadScope scope,
    OrganizerReadKey key,
  ) async {
    final owner = key.kind == OrganizerReadKind.goal
        ? OrganizerReadOwner.assistant
        : key.id == 3
        ? OrganizerReadOwner.user
        : key.id == 2
        ? OrganizerReadOwner.assistant
        : OrganizerReadOwner.unknown;
    return item(
      key.kind,
      key.id,
      owner,
      ownership: changedMetadata ? owned(owner, metadataRevision: 2) : null,
    );
  }

  @override
  Future<OrganizerReadChildrenPage> children(
    OrganizerReadScope scope,
    OrganizerReadKey key, {
    required int? cursor,
    required int limit,
  }) async {
    childrenRequests.add(key);
    final parent = await detail(scope, key);
    return OrganizerReadChildrenPage(
      scope: scope,
      parent: key,
      parentRevision: parent.revision,
      parentState: parent.status,
      parentOwnership: wrongParentOwnership
          ? owned(OrganizerReadOwner.user)
          : parent.ownership,
      progress: parent.progress,
      cursor: cursor,
      nextCursor: null,
      limit: limit,
      hasMore: false,
      items: key.kind == OrganizerReadKind.goal
          ? [
              for (final task in [
                item(OrganizerReadKind.task, 3, OrganizerReadOwner.user),
                item(OrganizerReadKind.task, 2, OrganizerReadOwner.assistant),
                item(OrganizerReadKind.task, 1, OrganizerReadOwner.unknown),
              ])
                OrganizerReadChild(
                  id: task.id,
                  ref: task.ref,
                  title: task.title,
                  status: task.status,
                  revision: task.revision,
                  ownership: task.ownership,
                ),
            ]
          : [],
    );
  }

  Future<void> close() => changes.close();
}

void main() {
  test(
    'ownership validation rejects inferred or malformed metadata, separates metadata and business revisions',
    () {
      expect(owned(OrganizerReadOwner.unknown).validFor(personal, 1), true);
      expect(
        owned(
          OrganizerReadOwner.user,
          metadataRevision: 2,
          sourceRecordRevision: 1,
        ).validFor(personal, 3),
        true,
      );
      expect(
        owned(
          OrganizerReadOwner.assistant,
          sourceRecordRevision: 4,
        ).validFor(personal, 3),
        false,
      );
      expect(
        owned(OrganizerReadOwner.user, scope: project).validFor(personal, 3),
        false,
      );
      final bogus = OrganizerReadOwnership(
        scope: personal,
        assignee: OrganizerReadOwner.user,
        metadataRevision: 0,
        provenance: OrganizerOwnershipProvenance.legacyUnclassified,
      );
      expect(bogus.validFor(personal, 3), false);
    },
  );
  test(
    'all three explicit groups, filters exact before paging; wrong ownership response never displayed',
    () async {
      final repo = OwnershipFixture(), bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await bloc.refresh();
      final all = bloc.state.collection(OrganizerReadKind.task).items;
      expect(all.map((i) => i.owner), [
        OrganizerReadOwner.user,
        OrganizerReadOwner.assistant,
        OrganizerReadOwner.unknown,
      ]);
      expect(all.last.ownership!.metadataRevision, 0);
      await bloc.setOwnerFilter(
        OrganizerReadKind.task,
        OrganizerReadOwner.assistant,
      );
      expect(repo.filters.last, OrganizerReadOwner.assistant);
      expect(
        bloc.state.collection(OrganizerReadKind.task).items.single.owner,
        OrganizerReadOwner.assistant,
      );
      expect(
        bloc.state.collection(OrganizerReadKind.goal).items.single.owner,
        OrganizerReadOwner.assistant,
      );
      repo.wrongFilter = true;
      await bloc.setOwnerFilter(
        OrganizerReadKind.task,
        OrganizerReadOwner.user,
      );
      expect(
        bloc.state.collection(OrganizerReadKind.task).stage,
        OrganizerReadStage.error,
      );
      expect(bloc.state.collection(OrganizerReadKind.task).items, isEmpty);
    },
  );
  test(
    'missing metadata in ownership mode denied, never inferred unknown',
    () async {
      final repo = OwnershipFixture()..missingOwnership = true,
          bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      await bloc.refresh();
      expect(
        bloc.state.collection(OrganizerReadKind.task).stage,
        OrganizerReadStage.error,
      );
      expect(bloc.state.collection(OrganizerReadKind.task).items, isEmpty);
    },
  );
  test(
    'goal progress includes differently owned children; separate metadata revision change invalidates stale view',
    () async {
      final repo = OwnershipFixture(), bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      const key = (kind: OrganizerReadKind.goal, id: 1);
      await bloc.refresh();
      await bloc.loadDetail(key);
      final details = bloc.state.details[key]!;
      expect(details.item!.owner, OrganizerReadOwner.assistant);
      expect(details.children.map((c) => c.owner), [
        OrganizerReadOwner.user,
        OrganizerReadOwner.assistant,
        OrganizerReadOwner.unknown,
      ]);
      expect(details.item!.progress.included, 3);
      repo.changedMetadata = true;
      await bloc.loadDetail(key);
      expect(
        bloc.state.collection(OrganizerReadKind.goal).failure,
        OrganizerReadFailureKind.stale,
      );
      expect(bloc.state.details[key], isNull);
    },
  );
  test(
    'child parent ownership mismatch invalidates the collection; revoked scope has no retained metadata',
    () async {
      final repo = OwnershipFixture(), bloc = OrganizerReadBloc(repo, personal);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      const key = (kind: OrganizerReadKind.goal, id: 1);
      await bloc.refresh();
      repo.wrongParentOwnership = true;
      await bloc.loadDetail(key);
      expect(bloc.state.collection(OrganizerReadKind.goal).items, isEmpty);
      expect(bloc.state.details[key], isNull);
      repo.revoke();
      expect(bloc.state.revoked, true);
      expect(bloc.state.collections, isEmpty);
    },
  );
}
