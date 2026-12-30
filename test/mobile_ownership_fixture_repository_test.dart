import 'dart:async';

import 'package:familiar/features/organizer/data/mobile_organizer_fixture_repository.dart';
import 'package:familiar/features/organizer/domain/organizer_read.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mobile_organizer_fixture_repository_test.dart'
    show personal, project, row, subtask, page, failure, grant;

const v12Grant = {
  'scope': 'personal',
  'read': true,
  'assignment_supported': true,
  'project_supported': false,
};
const classified = '2026-12-30T10:00:00.123456+00:00';
Map<String, dynamic> ownership(String assignee) => {
  'scope': 'personal',
  'project_id': null,
  'assignee': assignee,
  'metadata_rev': assignee == 'unknown' ? 0 : 1,
  'provenance': assignee == 'unknown' ? 'legacy_unclassified' : 'owner_adopted',
  'classified_by': assignee == 'unknown' ? null : 'owner-local',
  'classified_at': assignee == 'unknown' ? null : classified,
  'source_record_rev': assignee == 'unknown' ? null : 1,
};
Map<String, dynamic> ownedRow(
  OrganizerReadKind kind,
  int id,
  String assignee, {
  bool detail = false,
  int? goalId,
}) => {
  ...row(kind, id, detail: detail, goalId: goalId),
  'ownership': ownership(assignee),
};

class OwnershipWireFixture {
  OwnershipWireFixture(OrganizerFixtureWire wire, {bool newVersion = true}) {
    repo = MobileOrganizerFixtureRepository(
      grant: OrganizerFixtureGrant.fromFixtureMetadata(
        newVersion ? v12Grant : grant,
        ownershipMetadata: newVersion,
      ),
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
    'ownership mode explicitly bound to fixture metadata, never silently enables old grant',
    () async {
      expect(
        () => OrganizerFixtureGrant.fromFixtureMetadata(v12Grant),
        throwsA(failure(OrganizerReadFailureKind.invalidScope)),
      );
      expect(
        () => OrganizerFixtureGrant.fromFixtureMetadata(
          grant,
          ownershipMetadata: true,
        ),
        throwsA(failure(OrganizerReadFailureKind.invalidScope)),
      );
      expect(
        () => OrganizerFixtureGrant.fromFixtureMetadata({
          ...v12Grant,
          'project_supported': true,
        }, ownershipMetadata: true),
        throwsA(failure(OrganizerReadFailureKind.invalidScope)),
      );
      final old = OwnershipWireFixture(
        (call) async => page(call, []),
        newVersion: false,
      );
      addTearDown(old.close);
      expect(old.repo.ownershipAvailable, false);
      await expectLater(
        old.repo.load(
          personal,
          OrganizerReadKind.task,
          ownerFilter: OrganizerReadOwner.assistant,
          cursor: null,
          limit: 20,
        ),
        throwsA(failure(OrganizerReadFailureKind.malformed)),
      );
      expect(old.calls, isEmpty);
      expect(
        () => OrganizerFixtureCall(
          scope: personal,
          kind: OrganizerReadKind.task,
          route: OrganizerFixtureRoute.children,
          id: 3,
          ownerFilter: OrganizerReadOwner.user,
        ),
        throwsA(failure(OrganizerReadFailureKind.malformed)),
      );
      expect(
        () => OrganizerFixtureCall(
          scope: personal,
          kind: OrganizerReadKind.task,
          route: OrganizerFixtureRoute.detail,
          id: 3,
          ownerFilter: OrganizerReadOwner.user,
        ),
        throwsA(failure(OrganizerReadFailureKind.malformed)),
      );
    },
  );
  test(
    'filter sent only on permitted exact route; metadata source rev and class time preserved',
    () async {
      final fixture = OwnershipWireFixture(
        (call) async => page(call, [ownedRow(call.kind, 3, 'assistant')]),
      );
      addTearDown(fixture.close);
      final result = await fixture.repo.load(
        personal,
        OrganizerReadKind.task,
        ownerFilter: OrganizerReadOwner.assistant,
        cursor: null,
        limit: 20,
      );
      expect(fixture.calls.single.params, {
        'state': 'all',
        'assignee': 'assistant',
        'limit': '20',
      });
      expect(result.ownerFilter, OrganizerReadOwner.assistant);
      final meta = result.items.single.ownership!;
      expect(meta.assignee, OrganizerReadOwner.assistant);
      expect(meta.metadataRevision, 1);
      expect(meta.classifiedBy, 'owner-local');
      expect(meta.classifiedAt!.microsecond, 456);
      expect(meta.sourceRecordRevision, 1);
      expect(meta.provenance, OrganizerOwnershipProvenance.ownerAdopted);
    },
  );
  test(
    'ownership mode rejects missing object, forged provenance, scope, timestamp and extra fields',
    () async {
      for (final value in [
        row(OrganizerReadKind.task, 3),
        {
          ...ownedRow(OrganizerReadKind.task, 3, 'user'),
          'ownership': {
            ...ownership('user'),
            'scope': 'project',
            'project_id': 1,
          },
        },
        {
          ...ownedRow(OrganizerReadKind.task, 3, 'user'),
          'ownership': {...ownership('user'), 'classified_by': 'creator'},
        },
        {
          ...ownedRow(OrganizerReadKind.task, 3, 'user'),
          'ownership': {...ownership('user'), 'source_record_rev': 2},
        },
        {
          ...ownedRow(OrganizerReadKind.task, 3, 'user'),
          'ownership': {
            ...ownership('user'),
            'classified_at': '2026-02-31T10:00:00.123456+00:00',
          },
        },
        {
          ...ownedRow(OrganizerReadKind.task, 3, 'user'),
          'ownership': {
            ...ownership('user'),
            'source_record_digest': 'not exposed',
          },
        },
        {
          ...ownedRow(OrganizerReadKind.task, 3, 'unknown'),
          'ownership': {...ownership('unknown'), 'metadata_rev': 1},
        },
        {
          ...ownedRow(OrganizerReadKind.task, 3, 'unknown'),
          'ownership': {
            ...ownership('unknown'),
            'classified_by': 'owner-local',
          },
        },
      ]) {
        final fixture = OwnershipWireFixture(
          (call) async => page(call, [value]),
        );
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
    'server filtered page must return exact requested assignee; unknown is explicit',
    () async {
      final fixture = OwnershipWireFixture(
        (call) async => page(call, [ownedRow(call.kind, 3, 'unknown')]),
      );
      addTearDown(fixture.close);
      await expectLater(
        fixture.repo.load(
          personal,
          OrganizerReadKind.task,
          ownerFilter: OrganizerReadOwner.assistant,
          cursor: null,
          limit: 20,
        ),
        throwsA(failure(OrganizerReadFailureKind.malformed)),
      );
      final result = await fixture.repo.load(
        personal,
        OrganizerReadKind.task,
        ownerFilter: OrganizerReadOwner.unknown,
        cursor: null,
        limit: 20,
      );
      final meta = result.items.single.ownership!;
      expect(meta.assignee, OrganizerReadOwner.unknown);
      expect(meta.metadataRevision, 0);
      expect(meta.classifiedBy, isNull);
      expect(meta.classifiedAt, isNull);
      expect(meta.sourceRecordRevision, isNull);
    },
  );
  test(
    'mixed goal children retain separate ownership; subtask rows never inherit or accept independent metadata',
    () async {
      final fixture = OwnershipWireFixture((call) async {
        if (call.kind == OrganizerReadKind.goal) {
          return {
            ...page(call, [
              ownedRow(OrganizerReadKind.task, 4, 'assistant', goalId: 3),
              ownedRow(OrganizerReadKind.task, 2, 'unknown', goalId: 3),
            ], child: true),
            'parent_ownership': ownership('user'),
          };
        }
        return {
          ...page(call, [subtask(1, 3)], child: true),
          'parent_ownership': ownership('assistant'),
        };
      });
      addTearDown(fixture.close);
      final children = await fixture.repo.children(
        personal,
        (kind: OrganizerReadKind.goal, id: 3),
        cursor: null,
        limit: 20,
      );
      expect(children.parentOwnership!.assignee, OrganizerReadOwner.user);
      expect(children.items.map((c) => c.owner), [
        OrganizerReadOwner.assistant,
        OrganizerReadOwner.unknown,
      ]);
      final steps = await fixture.repo.children(
        personal,
        (kind: OrganizerReadKind.task, id: 3),
        cursor: null,
        limit: 20,
      );
      expect(steps.parentOwnership!.assignee, OrganizerReadOwner.assistant);
      expect(steps.items.single.ownership, isNull);
      final forged = OwnershipWireFixture(
        (call) async => {
          ...page(call, [
            {...subtask(1, 3), 'ownership': ownership('assistant')},
          ], child: true),
          'parent_ownership': ownership('assistant'),
        },
      );
      addTearDown(forged.close);
      await expectLater(
        forged.repo.children(
          personal,
          (kind: OrganizerReadKind.task, id: 3),
          cursor: null,
          limit: 20,
        ),
        throwsA(failure(OrganizerReadFailureKind.malformed)),
      );
    },
  );
  test(
    'project scope fails before wire even with ownership capability',
    () async {
      final fixture = OwnershipWireFixture((call) async => page(call, []));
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
    },
  );
}
