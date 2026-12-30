enum FileOrigin { personal, assistant, project }

enum FileKind { folder, text, markdown, code, photo, video, unsupported }

class FileScope {
  const FileScope.personal() : origin = FileOrigin.personal, projectId = null;
  const FileScope.assistant() : origin = FileOrigin.assistant, projectId = null;
  const FileScope.project(String id)
    : origin = FileOrigin.project,
      projectId = id;
  final FileOrigin origin;
  final String? projectId;
  @override
  bool operator ==(Object other) =>
      other is FileScope &&
      other.origin == origin &&
      other.projectId == projectId;
  @override
  int get hashCode => Object.hash(origin, projectId);
}

class DemoFile {
  const DemoFile({
    required this.scope,
    required this.id,
    required this.name,
    required this.kind,
    this.parentId,
    this.text = '',
    this.revision = 1,
  });
  final FileScope scope;
  final String id, name, text;
  final FileKind kind;
  final String? parentId;
  final int revision;
  bool get editable =>
      const {FileKind.text, FileKind.markdown, FileKind.code}.contains(kind);
  DemoFile revised(String body) => DemoFile(
    scope: scope,
    id: id,
    name: name,
    kind: kind,
    parentId: parentId,
    text: body,
    revision: revision + 1,
  );
}

class FilePage {
  FilePage(List<DemoFile> items, this.total) : items = List.unmodifiable(items);
  final List<DemoFile> items;
  final int total;
}

enum FileFailure { unavailable, invalidScope, notFound, invalidEdit, stale }

class FilesException implements Exception {
  const FilesException(this.failure);
  final FileFailure failure;
}

/// No path, URL, native access, upload or execution capability.
abstract interface class FileRepository {
  FilePage list(
    FileScope scope, {
    String? folderId,
    String query = '',
    int limit = 20,
  });
  DemoFile read(FileScope scope, String id);
  DemoFile save(FileScope scope, String id, int expectedRevision, String body);
}

class UnavailableFileRepository implements FileRepository {
  const UnavailableFileRepository();
  Never _deny() => throw const FilesException(FileFailure.unavailable);
  @override
  FilePage list(
    FileScope scope, {
    String? folderId,
    String query = '',
    int limit = 20,
  }) => _deny();
  @override
  DemoFile read(FileScope scope, String id) => _deny();
  @override
  DemoFile save(
    FileScope scope,
    String id,
    int expectedRevision,
    String body,
  ) => _deny();
}
