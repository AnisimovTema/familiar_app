import 'package:familiar/features/quick_notes/data/demo_quick_notes_repository.dart';
import 'package:familiar/features/quick_notes/data/demo_async_notes_repository.dart';
import 'package:familiar/features/quick_notes/domain/quick_notes.dart';
import 'package:familiar/features/quick_notes/presentation/quick_notes_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

const personal = QuickNoteScope.personal();
const library = QuickNoteScope.project('demo-project-library');
const studio = QuickNoteScope.project('demo-project-studio');
const foreign = QuickNoteScope.project('foreign');
Matcher failure(QuickNoteFailureKind kind) =>
    isA<QuickNoteFailure>().having((e) => e.kind, 'kind', kind);

DemoQuickNotesRepository repo({DateTime Function()? clock, bool seed = true}) =>
    DemoQuickNotesRepository(
      projectIds: [library.projectId!, studio.projectId!],
      russian: false,
      clock: clock,
      seed: seed,
    );

void main() {
  test(
    'typed scope membership and deterministic pages of 20, no duplicates',
    () {
      final repository = repo();
      final first = repository.list(personal, query: '', limit: 20);
      final more = repository.list(personal, query: '', limit: 40);
      expect(first.items.length, 20);
      expect(first.total, 24);
      expect(first.hasMore, isTrue);
      expect(more.items.length, 24);
      expect(more.hasMore, isFalse);
      expect(more.items.map((note) => note.id).toSet().length, 24);
      expect(
        more.items.take(20).map((note) => note.id),
        first.items.map((note) => note.id),
      );
      expect(first.items.every((note) => note.scope == personal), isTrue);
      expect(
        repository
            .list(library, query: '', limit: 20)
            .items
            .every((note) => note.scope == library),
        isTrue,
      );
      expect(
        () => repository.list(foreign, query: '', limit: 20),
        throwsA(failure(QuickNoteFailureKind.invalidScope)),
      );
    },
  );

  test(
    'create, title inference, markdown exact content, timestamp and revision update',
    () {
      var now = DateTime.utc(2026, 12, 30, 3);
      final repository = repo(clock: () => now, seed: false);
      const draft = QuickNoteDraft(
        body: '# Sample title\n\n**bold**\n',
        format: QuickNoteFormat.markdown,
      );
      final note = repository.create(library, draft);
      expect(note.title, 'Sample title');
      expect(note.draft.body, draft.body);
      expect(note.createdAt, now);
      expect(note.updatedAt, now);
      expect(note.revision, 1);
      now = now.add(const Duration(minutes: 2));
      final changed = repository.update(
        library,
        note.id,
        note.revision,
        const QuickNoteDraft(title: 'Explicit title', body: 'Changed'),
      );
      expect(changed.id, note.id);
      expect(changed.createdAt, note.createdAt);
      expect(changed.updatedAt, now);
      expect(changed.revision, 2);
      expect(changed.title, 'Explicit title');
      expect(
        repository.list(library, query: 'changed', limit: 20).items.single.id,
        note.id,
      );
      expect(
        repository.list(personal, query: 'changed', limit: 20).items,
        isEmpty,
      );
      expect(
        repository.list(studio, query: 'changed', limit: 20).items,
        isEmpty,
      );
    },
  );

  test(
    'wrong scope, missing ID, stale revision, invalid draft never change another note',
    () {
      final repository = repo(seed: false);
      final note = repository.create(
        library,
        const QuickNoteDraft(body: 'Project-only text'),
      );
      const replacement = QuickNoteDraft(body: 'Other');
      for (final scope in [personal, studio]) {
        expect(
          () => repository.update(scope, note.id, 1, replacement),
          throwsA(failure(QuickNoteFailureKind.notFound)),
        );
        expect(
          () => repository.archive(scope, note.id, 1),
          throwsA(failure(QuickNoteFailureKind.notFound)),
        );
      }
      expect(
        () => repository.update(library, note.id, 2, replacement),
        throwsA(failure(QuickNoteFailureKind.conflict)),
      );
      expect(
        () => repository.create(library, const QuickNoteDraft(body: ' ')),
        throwsA(failure(QuickNoteFailureKind.invalidDraft)),
      );
      expect(
        () => repository.create(foreign, replacement),
        throwsA(failure(QuickNoteFailureKind.invalidScope)),
      );
      expect(
        repository.list(library, query: '', limit: 20).items.single.draft.body,
        'Project-only text',
      );
      repository.archive(library, note.id, 1);
      expect(repository.list(library, query: '', limit: 20).items, isEmpty);
      expect(
        () => repository.archive(library, note.id, 1),
        throwsA(failure(QuickNoteFailureKind.conflict)),
      );
    },
  );

  test(
    'BLoC pages/search stay independently scoped and failures do not mutate',
    () async {
      final bloc = QuickNotesBloc(DemoAsyncNotesRepository(repo()));
      addTearDown(bloc.close);
      bloc.add(const QuickNotesOpened(personal));
      bloc.add(const QuickNotesOpened(library));
      bloc.add(const QuickNotesOpened(foreign));
      await pumpEventQueue();
      expect(bloc.state.page(personal)!.items.length, 20);
      expect(bloc.state.page(library)!.items.length, 3);
      expect(bloc.state.page(foreign), isNull);
      bloc.add(const QuickNotesMore(personal));
      await pumpEventQueue();
      expect(bloc.state.page(personal)!.items.length, 24);
      bloc.add(const QuickNotesSearched(library, 'sample 1'));
      await pumpEventQueue();
      expect(bloc.state.page(library)!.items.length, 1);
      expect(bloc.state.page(personal)!.items.length, 24);
      final projectNote = bloc.state.page(library)!.items.single;
      final request = Object();
      bloc.add(
        QuickNoteArchived(
          personal,
          request: request,
          id: projectNote.id,
          expectedRevision: projectNote.revision,
        ),
      );
      await pumpEventQueue();
      expect(bloc.state.result!.request, request);
      expect(bloc.state.result!.failure, QuickNoteFailureKind.notFound);
      expect(bloc.state.page(library)!.items.single.id, projectNote.id);
    },
  );

  test(
    'BLoC create/edit/delete reports exact request and session-reset repository is fresh',
    () async {
      final bloc = QuickNotesBloc(DemoAsyncNotesRepository(repo(seed: false)));
      final request = Object();
      bloc.add(
        QuickNoteSaved(
          personal,
          request: request,
          draft: const QuickNoteDraft(body: 'New'),
        ),
      );
      await pumpEventQueue();
      expect(bloc.state.result!.succeeded, isTrue);
      expect(bloc.state.result!.request, same(request));
      final note = bloc.state.page(personal)!.items.single;
      bloc.add(
        QuickNoteSaved(
          personal,
          request: Object(),
          id: note.id,
          expectedRevision: 1,
          draft: const QuickNoteDraft(body: 'Edited'),
        ),
      );
      await pumpEventQueue();
      expect(bloc.state.page(personal)!.items.single.title, 'Edited');
      bloc.add(
        QuickNoteArchived(
          personal,
          request: Object(),
          id: note.id,
          expectedRevision: 2,
        ),
      );
      await pumpEventQueue();
      expect(bloc.state.page(personal)!.items, isEmpty);
      await bloc.close();
      final fresh = QuickNotesBloc(DemoAsyncNotesRepository(repo(seed: false)));
      fresh.add(const QuickNotesOpened(personal));
      await pumpEventQueue();
      expect(fresh.state.page(personal)!.items, isEmpty);
      await fresh.close();
    },
  );
}
