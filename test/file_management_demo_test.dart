import 'package:familiar/features/files/data/demo_file_repository.dart';
import 'package:familiar/features/files/domain/files.dart';
import 'package:familiar/features/files/presentation/files_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher rejected(FileFailure failure) => throwsA(
  isA<FilesException>().having((error) => error.failure, 'failure', failure),
);

void main() {
  const personal = FileScope.personal();
  const assistant = FileScope.assistant();
  const projectA = FileScope.project('project-a');
  const projectB = FileScope.project('project-b');
  late FilesBloc bloc;
  late DateTime now;
  setUp(() {
    now = DateTime.utc(2026, 12, 31);
    bloc = FilesBloc(
      DemoFileRepository(
        projectIds: ['project-a', 'project-b'],
        now: () => now,
      ),
      enableDemoManagement: true,
    );
  });
  tearDown(() async {
    if (!bloc.isClosed) await bloc.close();
  });

  test(
    'sort and group before pagination, stable tie, search exact current folder',
    () {
      final first = bloc.list(
        personal,
        sort: FileSort.nameDescending,
        group: FileGroup.extension,
      );
      final full = bloc.list(
        personal,
        limit: 100,
        sort: FileSort.nameDescending,
        group: FileGroup.extension,
      );
      expect(
        first.items.map((f) => f.id),
        full.items.take(20).map((f) => f.id),
      );
      expect(full.items.first.kind, FileKind.folder);
      final keys = full.items
          .map((f) => fileGroupKey(f, FileGroup.extension))
          .toList();
      expect(keys.where((key) => key == 'ext:txt').length, 23);
      final txt = full.items.where((f) => f.kind == FileKind.text).toList();
      expect(txt.first.name, 'Sample 23.txt');
      expect(txt.last.name, 'Sample 01.txt');
      expect(
        bloc.list(personal, query: 'example', group: FileGroup.kind).items,
        isEmpty,
      );
      expect(
        bloc.list(personal, folderId: 'user:docs', query: 'example').total,
        2,
      );
      bloc.save(assistant, 'assistant:code', 1, 'const test = 2;');
      final revisions = bloc.list(
        assistant,
        folderId: 'assistant:docs',
        sort: FileSort.newestRevision,
      );
      expect(revisions.items.first.id, 'assistant:code');
    },
  );

  test('copy preview is inert, exact decision creates one scoped clone and cannot replay', () {
    final file = bloc.read(assistant, 'assistant:welcome');
    final plan = bloc.preview(
      file,
      FileOperationKind.copy,
      destinationParentId: 'assistant:docs',
    );
    expect(bloc.list(assistant, folderId: 'assistant:docs').total, 2);
    final receipt = bloc.commit(plan);
    expect(receipt.planId, plan.id);
    expect(receipt.file.id, isNot(file.id));
    expect(receipt.file.scope, assistant);
    expect(receipt.file.text, file.text);
    expect(receipt.file.parentId, 'assistant:docs');
    expect(bloc.list(assistant, folderId: 'assistant:docs').total, 3);
    expect(bloc.read(assistant, file.id).parentId, isNull);
    expect(() => bloc.commit(plan), rejected(FileFailure.stale));
    expect(
      () => bloc.read(projectA, receipt.file.id),
      rejected(FileFailure.notFound),
    );
  });

  test('move, reversible trash and restore preserve identity and increment revisions', () {
    final file = bloc.read(projectA, 'project-a:welcome');
    final moved = bloc
        .commit(
          bloc.preview(
            file,
            FileOperationKind.move,
            destinationParentId: 'project-a:docs',
          ),
        )
        .file;
    expect(moved.id, file.id);
    expect(moved.revision, 2);
    expect(
      bloc.list(projectA).items.map((f) => f.id),
      isNot(contains(file.id)),
    );
    final trashed = bloc
        .commit(bloc.preview(moved, FileOperationKind.trash))
        .file;
    expect(trashed.revision, 3);
    expect(() => bloc.read(projectA, file.id), rejected(FileFailure.notFound));
    expect(bloc.trash(projectA).single.id, file.id);
    expect(bloc.trash(projectB), isEmpty);
    final restored = bloc
        .commit(bloc.preview(trashed, FileOperationKind.restore))
        .file;
    expect(restored.id, file.id);
    expect(restored.parentId, moved.parentId);
    expect(restored.revision, 4);
    expect(bloc.trash(projectA), isEmpty);
    expect(bloc.read(projectA, file.id).text, file.text);
  });

  test('protected originals, foreign destination, folders and non-demo default denied', () {
    final file = bloc.read(personal, 'user:welcome');
    expect(bloc.canManage(personal), isFalse);
    for (final kind in FileOperationKind.values) {
      expect(
        () => bloc.preview(file, kind),
        rejected(FileFailure.protectedOriginal),
      );
    }
    final projectFile = bloc.read(projectA, 'project-a:welcome');
    expect(
      () => bloc.preview(
        projectFile,
        FileOperationKind.copy,
        destinationParentId: 'project-b:docs',
      ),
      rejected(FileFailure.notFound),
    );
    expect(
      () => bloc.preview(
        bloc.read(projectA, 'project-a:docs'),
        FileOperationKind.trash,
      ),
      rejected(FileFailure.invalidOperation),
    );
    final defaultBloc = FilesBloc(
      DemoFileRepository(projectIds: ['project-a']),
    );
    addTearDown(defaultBloc.close);
    expect(defaultBloc.canManage(projectA), isFalse);
    expect(
      () => defaultBloc.preview(projectFile, FileOperationKind.trash),
      rejected(FileFailure.unavailable),
    );
  });

  test(
    'reject, expiry, stale edit, exact identity and collision never apply',
    () {
      var file = bloc.read(assistant, 'assistant:welcome');
      final rejectedPlan = bloc.preview(file, FileOperationKind.trash);
      bloc.reject(rejectedPlan);
      expect(() => bloc.commit(rejectedPlan), rejected(FileFailure.stale));
      final expired = bloc.preview(file, FileOperationKind.trash);
      now = now.add(const Duration(minutes: 3));
      expect(() => bloc.commit(expired), rejected(FileFailure.expired));
      final stale = bloc.preview(
        file,
        FileOperationKind.move,
        destinationParentId: 'assistant:docs',
      );
      file = bloc.save(assistant, file.id, file.revision, 'changed');
      expect(() => bloc.commit(stale), rejected(FileFailure.stale));
      final plan = bloc.preview(
        file,
        FileOperationKind.copy,
        destinationParentId: 'assistant:docs',
      );
      final forged = FileOperationPlan(
        id: plan.id,
        scope: plan.scope,
        kind: plan.kind,
        sourceId: plan.sourceId,
        sourceRevision: plan.sourceRevision,
        sourceName: plan.sourceName,
        originalParentId: plan.originalParentId,
        destinationParentId: plan.destinationParentId,
        destinationName: plan.destinationName,
        expiresAt: plan.expiresAt,
      );
      expect(() => bloc.commit(forged), rejected(FileFailure.stale));
      bloc.commit(plan);
      expect(
        () => bloc.preview(
          file,
          FileOperationKind.move,
          destinationParentId: 'assistant:docs',
        ),
        rejected(FileFailure.collision),
      );
      final duplicate = bloc.preview(
        file,
        FileOperationKind.copy,
        destinationParentId: 'assistant:media',
      );
      final competing = bloc.preview(
        file,
        FileOperationKind.copy,
        destinationParentId: 'assistant:media',
      );
      bloc.commit(competing);
      expect(() => bloc.commit(duplicate), rejected(FileFailure.collision));
      expect(bloc.trash(assistant), isEmpty);
    },
  );

  test(
    'restore collision cannot overwrite; closing session rejects pending plans',
    () async {
      final original = bloc.read(assistant, 'assistant:welcome');
      final copy = bloc
          .commit(
            bloc.preview(
              original,
              FileOperationKind.copy,
              destinationParentId: 'assistant:docs',
            ),
          )
          .file;
      final trash = bloc
          .commit(bloc.preview(original, FileOperationKind.trash))
          .file;
      bloc.commit(
        bloc.preview(copy, FileOperationKind.move, destinationParentId: null),
      );
      expect(
        () => bloc.preview(trash, FileOperationKind.restore),
        rejected(FileFailure.collision),
      );
      expect(bloc.trash(assistant).single.id, original.id);
      final pending = bloc.preview(
        bloc.read(assistant, copy.id),
        FileOperationKind.trash,
      );
      await bloc.close();
      expect(() => bloc.commit(pending), rejected(FileFailure.unavailable));
      expect(
        () => bloc.read(assistant, copy.id),
        rejected(FileFailure.unavailable),
      );
    },
  );
}
