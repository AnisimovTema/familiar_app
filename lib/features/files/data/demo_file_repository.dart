import '../domain/files.dart';

/// Synthetic session-local tree. IDs are opaque and only exact membership
/// lookups are allowed; they never become filesystem paths.
class DemoFileRepository implements FileRepository {
  DemoFileRepository({required Iterable<String> projectIds}) {
    for (final scope in [
      const FileScope.personal(),
      const FileScope.assistant(),
      for (final id in projectIds) FileScope.project(id),
    ]) {
      _trees[scope] = {for (final file in _fixtures(scope)) file.id: file};
    }
  }
  final _trees = <FileScope, Map<String, DemoFile>>{};
  static Iterable<DemoFile> _fixtures(FileScope scope) sync* {
    final prefix = switch (scope.origin) {
      FileOrigin.personal => 'user',
      FileOrigin.assistant => 'assistant',
      FileOrigin.project => scope.projectId!,
    };
    DemoFile file(
      String suffix,
      String name,
      FileKind kind, {
      String? parent,
      String text = '',
    }) => DemoFile(
      scope: scope,
      id: '$prefix:$suffix',
      name: name,
      kind: kind,
      parentId: parent == null ? null : '$prefix:$parent',
      text: text,
    );
    yield file('docs', 'Documents', FileKind.folder);
    yield file('media', 'Media', FileKind.folder);
    yield file(
      'welcome',
      'Readme.md',
      FileKind.markdown,
      text: '# Local fixture\nA synthetic $prefix document.\n',
    );
    yield file(
      'text',
      'Example.txt',
      FileKind.text,
      parent: 'docs',
      text: 'Synthetic text only.\n',
    );
    yield file(
      'code',
      'example.dart',
      FileKind.code,
      parent: 'docs',
      text: 'const answer = 42;\n',
    );
    yield file('photo', 'Illustration.png', FileKind.photo, parent: 'media');
    yield file('video', 'Example.mp4', FileKind.video, parent: 'media');
    yield file('unknown', 'Unknown.bin', FileKind.unsupported, parent: 'media');
    if (scope.origin == FileOrigin.personal) {
      for (var i = 1; i <= 23; i++) {
        yield file(
          'sample$i',
          'Sample ${i.toString().padLeft(2, '0')}.txt',
          FileKind.text,
          text: 'Synthetic sample $i',
        );
      }
    }
  }

  Map<String, DemoFile> _tree(FileScope scope) =>
      _trees[scope] ?? (throw const FilesException(FileFailure.invalidScope));

  @override
  DemoFile read(FileScope scope, String id) =>
      _tree(scope)[id] ?? (throw const FilesException(FileFailure.notFound));
  @override
  FilePage list(
    FileScope scope, {
    String? folderId,
    String query = '',
    int limit = 20,
  }) {
    final tree = _tree(scope);
    if (folderId != null && read(scope, folderId).kind != FileKind.folder) {
      throw const FilesException(FileFailure.notFound);
    }
    final needle = query.trim().toLowerCase();
    final list =
        tree.values
            .where(
              (f) =>
                  f.parentId == folderId &&
                  f.name.toLowerCase().contains(needle),
            )
            .toList()
          ..sort((a, b) {
            final kind = (a.kind == FileKind.folder ? 0 : 1).compareTo(
              b.kind == FileKind.folder ? 0 : 1,
            );
            return kind != 0 ? kind : a.name.compareTo(b.name);
          });
    return FilePage(list.take(limit.clamp(1, 200)).toList(), list.length);
  }

  @override
  DemoFile save(FileScope scope, String id, int expectedRevision, String body) {
    final file = read(scope, id);
    if (!file.editable || body.length > 16000) {
      throw const FilesException(FileFailure.invalidEdit);
    }
    if (file.revision != expectedRevision) {
      throw const FilesException(FileFailure.stale);
    }
    final revised = file.revised(body);
    _tree(scope)[id] = revised;
    return revised;
  }
}
