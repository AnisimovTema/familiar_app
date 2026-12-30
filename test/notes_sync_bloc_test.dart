import 'dart:async';

import 'package:familiar/features/quick_notes/data/demo_async_notes_repository.dart';
import 'package:familiar/features/quick_notes/data/demo_quick_notes_repository.dart';
import 'package:familiar/features/quick_notes/domain/notes_sync.dart';
import 'package:familiar/features/quick_notes/domain/quick_notes.dart';
import 'package:familiar/features/quick_notes/presentation/quick_notes_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

const personal = QuickNoteScope.personal();
const project = QuickNoteScope.project('1');
const foreign = QuickNoteScope.project('2');
const op = '0123456789abcdef0123456789abcdef';
const draft = QuickNoteDraft(body: '# literal\n\n');
DemoAsyncNotesRepository demo() => DemoAsyncNotesRepository(
  DemoQuickNotesRepository(projectIds: ['1', '2'], russian: false, seed: false),
);
NotesMutation create([QuickNoteScope scope = personal]) => NotesMutation(
  operationId: op,
  scope: scope,
  kind: NotesMutationKind.create,
  draft: draft,
);

class ControlledNotes implements AsyncQuickNotesRepository {
  final delegate = demo();
  final changes = StreamController<QuickNoteScope>.broadcast(sync: true);
  final stamps = <QuickNoteScope, Object>{
    personal: Object(),
    project: Object(),
    foreign: Object(),
  };
  final requests = <NotesMutation>[], recoveries = <NotesMutation>[];
  final listRequests = <(QuickNoteScope, String, Completer<QuickNotesPage>)>[];
  final submitRequests = <Completer<NotesReceipt>>[];
  bool delayReads = false,
      delaySubmit = false,
      loseResponse = false,
      malformed = false;
  final readOnly = <QuickNoteScope>{};
  @override
  bool get isDemo => false;
  @override
  Object? scopeStamp(QuickNoteScope scope) => stamps[scope];
  @override
  bool canWrite(QuickNoteScope scope) =>
      stamps.containsKey(scope) && !readOnly.contains(scope);
  @override
  Stream<QuickNoteScope> get invalidatedScopes => changes.stream;
  void revoke(QuickNoteScope scope) {
    stamps.remove(scope);
    changes.add(scope);
  }

  @override
  Future<QuickNotesPage> list(
    QuickNoteScope scope, {
    required String query,
    required int limit,
    required bool archived,
  }) {
    if (!delayReads) {
      return delegate.list(
        scope,
        query: query,
        limit: limit,
        archived: archived,
      );
    }
    final completer = Completer<QuickNotesPage>();
    listRequests.add((scope, query, completer));
    return completer.future;
  }

  @override
  Future<NotesReceipt> submit(NotesMutation command) async {
    requests.add(command);
    if (delaySubmit) {
      final result = Completer<NotesReceipt>();
      submitRequests.add(result);
      return result.future;
    }
    final receipt = await delegate.submit(command);
    if (loseResponse) {
      throw const QuickNoteFailure(QuickNoteFailureKind.unconfirmed);
    }
    if (malformed) {
      return NotesReceipt(
        operationId: 'other',
        kind: command.kind,
        note: receipt.note,
      );
    }
    return receipt;
  }

  @override
  Future<NotesReceipt> recover(NotesMutation command) {
    recoveries.add(command);
    return delegate.recover(command);
  }

  Future<void> close() => changes.close();
}

void main() {
  test(
    'explicit retry of uncertain command reuses same identity without duplicate',
    () async {
      final repo = ControlledNotes()..loseResponse = true;
      final bloc = QuickNotesBloc(repo, operationId: () => op);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      bloc.add(QuickNoteSaved(personal, request: Object(), draft: draft));
      await pumpEventQueue();
      expect(bloc.state.result!.unconfirmed, true);
      repo.loseResponse = false;
      bloc.add(const QuickNoteRetryOriginal(personal));
      await pumpEventQueue();
      expect(repo.requests, hasLength(2));
      expect(repo.requests.last, same(repo.requests.first));
      expect(bloc.state.result!.succeeded, true);
      expect(bloc.state.page(personal)!.items, hasLength(1));
    },
  );
  test(
    'demo receipt replay retains original note after update/archive/restore, no hard delete',
    () async {
      final repo = demo();
      final created = await repo.submit(create());
      final update = NotesMutation(
        operationId: '1' * 32,
        scope: personal,
        kind: NotesMutationKind.update,
        noteId: created.note.id,
        expectedRevision: 1,
        draft: const QuickNoteDraft(body: 'new'),
      );
      final updated = await repo.submit(update);
      expect(updated.note.revision, 2);
      final noop = await repo.submit(
        NotesMutation(
          operationId: '4' * 32,
          scope: personal,
          kind: NotesMutationKind.update,
          noteId: created.note.id,
          expectedRevision: 2,
          draft: updated.note.draft,
        ),
      );
      expect(noop.note.revision, 2);
      expect((await repo.recover(create())).note.draft.body, draft.body);
      expect((await repo.submit(create())).note.revision, 1);
      final archive = NotesMutation(
        operationId: '2' * 32,
        scope: personal,
        kind: NotesMutationKind.archive,
        noteId: created.note.id,
        expectedRevision: 2,
      );
      expect((await repo.submit(archive)).note.archived, true);
      expect(
        (await repo.list(
          personal,
          query: '',
          limit: 20,
          archived: false,
        )).items,
        isEmpty,
      );
      expect(
        (await repo.list(
          personal,
          query: '',
          limit: 20,
          archived: true,
        )).items.single.id,
        created.note.id,
      );
      final restore = NotesMutation(
        operationId: '3' * 32,
        scope: personal,
        kind: NotesMutationKind.restore,
        noteId: created.note.id,
        expectedRevision: 3,
      );
      expect((await repo.submit(restore)).note.revision, 4);
      expect(
        (await repo.list(
          personal,
          query: '',
          limit: 20,
          archived: false,
        )).items.single.draft.body,
        'new',
      );
      expect((await repo.recover(archive)).note.archived, true);
      await expectLater(
        repo.submit(create(project)),
        throwsA(isA<QuickNoteFailure>()),
      );
    },
  );

  test(
    'lost response blocks duplicate write and recovery retains exact immutable operation',
    () async {
      final repo = ControlledNotes()..loseResponse = true;
      final bloc = QuickNotesBloc(repo, operationId: () => op);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      final request = Object();
      bloc.add(QuickNoteSaved(personal, request: request, draft: draft));
      await pumpEventQueue();
      expect(bloc.state.result!.unconfirmed, true);
      expect(bloc.state.result!.succeeded, false);
      expect(
        bloc.state.pending[personal]!.status,
        NotesPendingStatus.unconfirmed,
      );
      bloc.add(
        QuickNoteSaved(
          personal,
          request: Object(),
          draft: const QuickNoteDraft(body: 'duplicate'),
        ),
      );
      await pumpEventQueue();
      expect(repo.requests, hasLength(1));
      bloc.add(const QuickNoteRecover(personal));
      await pumpEventQueue();
      expect(repo.recoveries.single, same(repo.requests.single));
      expect(bloc.state.result!.request, same(request));
      expect(bloc.state.result!.succeeded, true);
      expect(bloc.state.pending, isEmpty);
      expect(bloc.state.page(personal)!.items.single.draft.body, draft.body);
    },
  );

  test(
    'malformed receipt is unconfirmed, no optimistic result; recover original',
    () async {
      final repo = ControlledNotes()..malformed = true;
      final bloc = QuickNotesBloc(repo, operationId: () => op);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      bloc.add(QuickNoteSaved(personal, request: Object(), draft: draft));
      await pumpEventQueue();
      expect(bloc.state.result!.unconfirmed, true);
      expect(bloc.state.page(personal), isNull);
      bloc.add(const QuickNoteRecover(personal));
      await pumpEventQueue();
      expect(bloc.state.result!.succeeded, true);
    },
  );

  test(
    'out of order search and revocation suppress foreign stale data',
    () async {
      final repo = ControlledNotes()..delayReads = true;
      final bloc = QuickNotesBloc(repo);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      bloc.add(const QuickNotesSearched(personal, 'old'));
      bloc.add(const QuickNotesSearched(personal, 'new'));
      bloc.add(const QuickNotesSearched(project, 'other'));
      await pumpEventQueue();
      final newest = repo.listRequests.singleWhere((r) => r.$2 == 'new');
      newest.$3.complete(
        QuickNotesPage(
          scope: personal,
          query: 'new',
          limit: 20,
          total: 0,
          items: [],
        ),
      );
      await pumpEventQueue();
      expect(bloc.state.page(personal)!.query, 'new');
      repo.revoke(project);
      await pumpEventQueue();
      repo.listRequests
          .singleWhere((r) => r.$2 == 'old')
          .$3
          .complete(
            QuickNotesPage(
              scope: personal,
              query: 'old',
              limit: 20,
              total: 0,
              items: [],
            ),
          );
      repo.listRequests
          .singleWhere((r) => r.$1 == project)
          .$3
          .complete(
            QuickNotesPage(
              scope: project,
              query: 'other',
              limit: 20,
              total: 0,
              items: [],
            ),
          );
      await pumpEventQueue();
      expect(bloc.state.page(personal)!.query, 'new');
      expect(bloc.state.page(project), isNull);
      expect(bloc.state.errors[project], QuickNoteFailureKind.revoked);
    },
  );

  test(
    'revoke while writing removes pending and suppresses late confirmed receipt',
    () async {
      final repo = ControlledNotes()..delaySubmit = true;
      final bloc = QuickNotesBloc(repo, operationId: () => op);
      addTearDown(() async {
        await bloc.close();
        await repo.close();
      });
      bloc.add(QuickNoteSaved(project, request: Object(), draft: draft));
      await pumpEventQueue();
      expect(
        bloc.state.pending[project]!.status,
        NotesPendingStatus.submitting,
      );
      repo.revoke(project);
      await pumpEventQueue();
      final receipt = await repo.delegate.submit(repo.requests.single);
      repo.submitRequests.single.complete(receipt);
      await pumpEventQueue();
      expect(bloc.state.pending[project], isNull);
      expect(bloc.state.page(project), isNull);
      expect(bloc.state.result, isNull);
      expect(bloc.state.errors[project], QuickNoteFailureKind.revoked);
    },
  );

  test('read-only grant forbids write prior to submission', () async {
    final repo = ControlledNotes()..readOnly.add(project);
    final bloc = QuickNotesBloc(repo);
    addTearDown(() async {
      await bloc.close();
      await repo.close();
    });
    bloc.add(const QuickNotesOpened(project));
    bloc.add(QuickNoteSaved(project, request: Object(), draft: draft));
    await pumpEventQueue();
    expect(repo.requests, isEmpty);
    expect(bloc.state.result!.failure, QuickNoteFailureKind.invalidScope);
    expect(bloc.state.page(project), isNotNull);
  });
}
