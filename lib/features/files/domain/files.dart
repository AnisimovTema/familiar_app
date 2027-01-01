enum FileOrigin { personal, assistant, project }

enum FileKind { folder, text, markdown, code, photo, video, unsupported }

enum FileSort { nameAscending, nameDescending, kind, newestRevision }

enum FileGroup { none, kind, extension }

/// Group only facts already present in the fixture; no guessed dates/sizes.
String fileGroupKey(DemoFile file, FileGroup group) {
  if (group == FileGroup.none) return '';
  if (file.kind == FileKind.folder) return 'folder';
  if (group == FileGroup.kind) return 'kind:${file.kind.name}';
  final dot = file.name.lastIndexOf('.');
  return dot > 0 && dot < file.name.length - 1
      ? 'ext:${file.name.substring(dot + 1).toLowerCase()}'
      : 'ext:';
}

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
  FilePage(
    List<DemoFile> items,
    this.total, {
    Map<String, List<DemoFile>> folderTrails = const {},
  }) : items = List.unmodifiable(items),
       folderTrails = Map.unmodifiable({
         for (final entry in folderTrails.entries)
           entry.key: List<DemoFile>.unmodifiable(entry.value),
       });
  final List<DemoFile> items;
  final int total;

  /// Exact same-scope ancestors in a demo whole-scope search; never native paths.
  final Map<String, List<DemoFile>> folderTrails;
}

enum FileFailure {
  unavailable,
  invalidScope,
  notFound,
  invalidEdit,
  stale,
  protectedOriginal,
  collision,
  invalidOperation,
  expired,
  capacity,
}

/// Local demo plans are never an owner permission or a Core execution receipt.
enum FileOperationKind { copy, move, trash, restore }

class FileOperationPlan {
  const FileOperationPlan({
    required this.id,
    required this.scope,
    required this.kind,
    required this.sourceId,
    required this.sourceRevision,
    required this.sourceName,
    required this.originalParentId,
    required this.destinationParentId,
    required this.destinationName,
    required this.expiresAt,
  });
  final String id, sourceId, sourceName;
  final FileScope scope;
  final FileOperationKind kind;
  final int sourceRevision;
  final String? originalParentId, destinationParentId, destinationName;
  final DateTime expiresAt;
}

class FileOperationReceipt {
  const FileOperationReceipt({
    required this.planId,
    required this.kind,
    required this.file,
  });
  final String planId;
  final FileOperationKind kind;
  final DemoFile file;
}

/// Separate capability; reading/editing demo text cannot grant management.
/// No filesystem path, OS authorization, real transport or permanent purge.
abstract interface class DemoFileManagementRepository {
  bool canManage(FileScope scope);
  List<DemoFile> destinations(FileScope scope);
  List<DemoFile> trash(FileScope scope);
  FileOperationPlan preview(
    FileScope scope,
    String id,
    int expectedRevision,
    FileOperationKind kind, {
    String? destinationParentId,
  });
  FileOperationReceipt commit(FileOperationPlan plan);
  void reject(FileOperationPlan plan);
  void clearPlans();
}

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
    bool searchAllFolders = false,
    int limit = 20,
    FileSort sort = FileSort.nameAscending,
    FileGroup group = FileGroup.none,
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
    bool searchAllFolders = false,
    int limit = 20,
    FileSort sort = FileSort.nameAscending,
    FileGroup group = FileGroup.none,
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
