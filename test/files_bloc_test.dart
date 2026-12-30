import 'package:familiar/features/files/data/demo_file_repository.dart';
import 'package:familiar/features/files/domain/files.dart';
import 'package:familiar/features/files/presentation/files_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const personal = FileScope.personal();
  const assistant = FileScope.assistant();
  const project = FileScope.project('project-a');
  late FilesBloc bloc;
  setUp(
    () => bloc = FilesBloc(
      DemoFileRepository(projectIds: ['project-a', 'project-b']),
    ),
  );
  tearDown(() => bloc.close());
  test('bounded folder listing, page growth and stable IDs', () {
    final initial = bloc.list(personal);
    final full = bloc.list(personal, limit: 40);
    expect(initial.items.length, 20);
    expect(full.total, 26);
    expect(
      initial.items.map((f) => f.id),
      full.items.take(20).map((f) => f.id),
    );
    expect(full.items.map((f) => f.id).toSet().length, full.total);
    expect(
      bloc.list(personal, query: 'sample 23').items.single.id,
      'user:sample23',
    );
    expect(
      bloc.list(personal, folderId: 'user:docs').items.map((f) => f.id),
      contains('user:code'),
    );
    expect(bloc.list(personal, query: 'example').items, isEmpty);
  });
  test(
    'exact scope boundaries, foreign ID, invalid path and folder denied',
    () {
      for (final (scope, id) in [
        (personal, 'assistant:welcome'),
        (assistant, 'user:welcome'),
        (project, 'project-b:welcome'),
        (project, '../project-b:welcome'),
        (const FileScope.project('unknown'), 'unknown:welcome'),
      ]) {
        expect(() => bloc.read(scope, id), throwsA(isA<FilesException>()));
        expect(
          () => bloc.save(scope, id, 1, 'no'),
          throwsA(isA<FilesException>()),
        );
      }
      expect(
        () => bloc.list(project, folderId: 'project-b:docs'),
        throwsA(isA<FilesException>()),
      );
      expect(
        () => bloc.list(project, folderId: 'project-a:welcome'),
        throwsA(isA<FilesException>()),
      );
      expect(bloc.list(project).items.every((f) => f.scope == project), isTrue);
    },
  );
  test(
    'revision conflicts, exact text preservation and media cannot be edited',
    () {
      const body = 'const x = 2;\n\n';
      final saved = bloc.save(personal, 'user:code', 1, body);
      expect(saved.text, body);
      expect(saved.revision, 2);
      expect(bloc.state, 1);
      expect(
        () => bloc.save(personal, 'user:code', 1, 'old'),
        throwsA(isA<FilesException>()),
      );
      expect(bloc.read(personal, 'user:code').text, body);
      expect(bloc.read(assistant, 'assistant:code').revision, 1);
      for (final id in [
        'user:photo',
        'user:video',
        'user:unknown',
        'user:docs',
      ]) {
        expect(
          () => bloc.save(personal, id, 1, 'no'),
          throwsA(isA<FilesException>()),
        );
      }
      expect(
        () => bloc.save(personal, 'user:code', 2, 'x' * 16001),
        throwsA(isA<FilesException>()),
      );
    },
  );
  test('default unavailable adapter has no capabilities', () {
    const repo = UnavailableFileRepository();
    expect(() => repo.list(personal), throwsA(isA<FilesException>()));
    expect(
      () => repo.read(personal, 'user:welcome'),
      throwsA(isA<FilesException>()),
    );
    expect(
      () => repo.save(personal, 'user:welcome', 1, 'no'),
      throwsA(isA<FilesException>()),
    );
  });
}
