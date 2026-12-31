import 'dart:async';

import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/quick_notes/data/mobile_notes_fixture_repository.dart';
import 'package:familiar/features/quick_notes/domain/notes_sync.dart';
import 'package:familiar/features/quick_notes/domain/quick_notes.dart';
import 'package:flutter_test/flutter_test.dart';

const personal = QuickNoteScope.personal();
const project = QuickNoteScope.project('1');
const foreign = QuickNoteScope.project('2');
const op = '0123456789abcdef0123456789abcdef';
const nid = '0123456789abcdef0123456789abcdea';
const stamp = '2026-12-30T10:00:00.123456+00:00';
Matcher failure(QuickNoteFailureKind kind) =>
    isA<QuickNoteFailure>().having((e) => e.kind, 'kind', kind);
Map<String, dynamic> note({
  String id = nid,
  int? projectId,
  int revision = 1,
  bool archived = false,
  String title = 'title',
  String body = 'body',
  String date = stamp,
}) => {
  'id': id,
  'project_id': projectId,
  'title': title,
  'body': body,
  'created_at': stamp,
  'updated_at': date,
  'rev': revision,
  'archived': archived,
};
Map<String, dynamic> page(
  NotesFixtureCall call,
  List<Map<String, dynamic>> items, {
  bool more = false,
}) => {
  'items': items,
  'limit': call.limit,
  'offset': call.offset,
  'has_more': more,
};
NotesMutation command({
  QuickNoteScope scope = personal,
  QuickNoteDraft draft = const QuickNoteDraft(title: 'title', body: 'body'),
}) => NotesMutation(
  operationId: op,
  scope: scope,
  kind: NotesMutationKind.create,
  draft: draft,
);
Map<String, dynamic> receipt(
  Map<String, dynamic> item, {
  String id = op,
  String kind = 'create',
}) => {'operation_id': id, 'kind': kind, 'note': item};

class Fixture {
  Fixture(NotesFixtureWire wire) {
    repo = MobileNotesFixtureRepository(
      grants: [
        const NotesFixtureGrant(scope: personal, write: true),
        const NotesFixtureGrant(scope: project, write: false),
      ],
      wire: (call) {
        calls.add(call);
        return wire(call);
      },
      sessionCurrent: () => active,
      sessionInvalidations: invalidations.stream,
    );
  }
  final calls = <NotesFixtureCall>[];
  final invalidations = StreamController<void>.broadcast(sync: true);
  bool active = true;
  late final MobileNotesFixtureRepository repo;
  Future<void> close() async {
    await repo.dispose();
    await invalidations.close();
  }
}

void main() {
  test(
    'closed request routes, exact query shape and literal text body; malformed IDs and text rejected',
    () {
      final create = NotesFixtureCall(
        scope: personal,
        route: NotesFixtureRoute.submit,
        command: command(
          draft: const QuickNoteDraft(title: ' Ж ', body: ' # literal\n'),
        ),
      );
      expect(create.method, 'POST');
      expect(create.path, ['notes', 'personal', 'operations']);
      expect(create.params, isNull);
      expect(create.body, {
        'operation_id': op,
        'kind': 'create',
        'title': ' Ж ',
        'body': ' # literal\n',
      });
      final list = NotesFixtureCall(
        scope: project,
        route: NotesFixtureRoute.list,
        query: 'Ж',
        archived: true,
        offset: 20,
      );
      expect(list.method, 'GET');
      expect(list.path, ['notes', 'projects', '1']);
      expect(list.params, {
        'query': 'Ж',
        'limit': '20',
        'offset': '20',
        'archive': 'archived',
      });
      expect(list.body, isNull);
      for (final scope in [
        const QuickNoteScope.project('01'),
        const QuickNoteScope.project('../1'),
        const QuickNoteScope.project('9007199254740992'),
      ]) {
        expect(
          () => NotesFixtureCall(scope: scope, route: NotesFixtureRoute.list),
          throwsA(failure(QuickNoteFailureKind.invalidScope)),
        );
      }
      for (final body in ['bad\u0000', String.fromCharCode(0xd800)]) {
        expect(
          () => NotesFixtureCall(
            scope: personal,
            route: NotesFixtureRoute.submit,
            command: command(draft: QuickNoteDraft(body: body)),
          ),
          throwsA(failure(QuickNoteFailureKind.invalidDraft)),
        );
      }
      expect(
        () => NotesFixtureCall(
          scope: personal,
          route: NotesFixtureRoute.submit,
          command: command(
            draft: const QuickNoteDraft(
              body: 'literal',
              format: QuickNoteFormat.markdown,
            ),
          ),
        ),
        throwsA(failure(QuickNoteFailureKind.invalidDraft)),
      );
      expect(
        () => NotesFixtureCall(
          scope: personal,
          route: NotesFixtureRoute.detail,
          id: '../note',
        ),
        throwsA(failure(QuickNoteFailureKind.invalidDraft)),
      );
    },
  );

  test(
    'unknown total pagination uses exact offset, bounded pages and no duplicates',
    () async {
      final fixture = Fixture((call) async {
        final rows = [
          for (
            var i = call.offset;
            i < (call.offset + call.limit).clamp(0, 43);
            i++
          )
            note(id: i.toRadixString(16).padLeft(32, '0')),
        ];
        return page(call, rows, more: call.offset + rows.length < 43);
      });
      addTearDown(fixture.close);
      final first = await fixture.repo.list(
        personal,
        query: '',
        limit: 20,
        archived: false,
      );
      expect(first.total, isNull);
      expect(first.hasMore, true);
      final all = await fixture.repo.list(
        personal,
        query: '',
        limit: 60,
        archived: false,
      );
      expect(all.items, hasLength(43));
      expect(all.hasMore, false);
      expect(all.items.map((n) => n.id).toSet(), hasLength(43));
      expect(fixture.calls.map((c) => c.offset), [0, 0, 20, 40]);
      expect(fixture.calls.every((c) => c.limit <= 20), true);
    },
  );

  test(
    'wrong scope, duplicate rows, invalid date, unknown keys and wrong page shape denied',
    () async {
      for (final mode in ['foreign', 'duplicate', 'date', 'unknown', 'shape']) {
        final fixture = Fixture((call) async {
          final items = switch (mode) {
            'foreign' => [note(projectId: 1)],
            'duplicate' => [note(), note()],
            'date' => [note(date: '2026-02-31T10:00:00.123456+00:00')],
            'unknown' => [
              {...note(), 'secret': 'extra'},
            ],
            _ => [note()],
          };
          return {...page(call, items), if (mode == 'shape') 'offset': 2};
        });
        try {
          await expectLater(
            fixture.repo.list(personal, query: '', limit: 20, archived: false),
            throwsA(failure(QuickNoteFailureKind.invalidReceipt)),
          );
        } finally {
          await fixture.close();
        }
      }
    },
  );

  test(
    'receipt mismatch is never confirmed; malformed revision or changed body denied',
    () async {
      for (final data in [
        receipt(note(), id: '0' * 32),
        receipt(note(projectId: 1)),
        receipt(note(revision: 2)),
        receipt(note(body: 'different')),
      ]) {
        final fixture = Fixture((_) async => data);
        try {
          await expectLater(
            fixture.repo.submit(command()),
            throwsA(failure(QuickNoteFailureKind.invalidReceipt)),
          );
        } finally {
          await fixture.close();
        }
      }
    },
  );

  test(
    'read-only and unknown scope fail before wire; revoked reply invalidates exact scope only',
    () async {
      final fixture = Fixture((call) async {
        if (call.scope.isPersonal) {
          throw const PairingFailure(PairingFailureKind.notFound);
        }
        return page(call, [note(projectId: 1)]);
      });
      addTearDown(fixture.close);
      await expectLater(
        fixture.repo.submit(command(scope: project)),
        throwsA(failure(QuickNoteFailureKind.invalidScope)),
      );
      await expectLater(
        fixture.repo.list(foreign, query: '', limit: 20, archived: false),
        throwsA(failure(QuickNoteFailureKind.invalidScope)),
      );
      expect(fixture.calls, isEmpty);
      final invalid = fixture.repo.invalidatedScopes.first;
      await expectLater(
        fixture.repo.list(personal, query: '', limit: 20, archived: false),
        throwsA(failure(QuickNoteFailureKind.revoked)),
      );
      expect(await invalid, personal);
      expect(fixture.repo.scopeStamp(personal), isNull);
      expect(
        (await fixture.repo.list(
          project,
          query: '',
          limit: 20,
          archived: false,
        )).items.single.scope,
        project,
      );
    },
  );

  test(
    '404 receipt only checks exact read scope; no new operation or inferred result',
    () async {
      final fixture = Fixture((call) async {
        if (call.route == NotesFixtureRoute.receipt) {
          throw const PairingFailure(PairingFailureKind.notFound);
        }
        return page(call, []);
      });
      addTearDown(fixture.close);
      await expectLater(
        fixture.repo.recover(command()),
        throwsA(failure(QuickNoteFailureKind.unconfirmed)),
      );
      expect(fixture.calls.map((c) => c.route), [
        NotesFixtureRoute.receipt,
        NotesFixtureRoute.list,
      ]);
      expect(
        fixture.calls.every((c) => c.scope == personal && c.method == 'GET'),
        true,
      );
    },
  );
  test(
    'session revocation drops late data and denies all formerly granted scopes',
    () async {
      final result = Completer<Map<String, dynamic>>();
      final fixture = Fixture((_) => result.future);
      addTearDown(fixture.close);
      final pending = fixture.repo.list(
        personal,
        query: '',
        limit: 20,
        archived: false,
      );
      final assertion = expectLater(
        pending,
        throwsA(failure(QuickNoteFailureKind.revoked)),
      );
      fixture.active = false;
      fixture.invalidations.add(null);
      result.complete(page(fixture.calls.single, [note()]));
      await assertion;
      expect(fixture.repo.scopeStamp(project), isNull);
    },
  );
  test(
    'mutating network/timeout remains unconfirmed with no auto retry',
    () async {
      for (final kind in [
        PairingFailureKind.network,
        PairingFailureKind.timeout,
        PairingFailureKind.protocol,
        PairingFailureKind.unavailable,
      ]) {
        final fixture = Fixture((_) async => throw PairingFailure(kind));
        try {
          await expectLater(
            fixture.repo.submit(command()),
            throwsA(failure(QuickNoteFailureKind.unconfirmed)),
          );
          expect(fixture.calls, hasLength(1));
        } finally {
          await fixture.close();
        }
      }
    },
  );
}
