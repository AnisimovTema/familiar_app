import '../domain/files.dart';

/// Synthetic session-local tree. IDs are opaque and only exact membership
/// lookups are allowed; they never become filesystem paths.
class DemoFileRepository
    implements FileRepository, DemoFileManagementRepository {
  DemoFileRepository({
    required Iterable<String> projectIds,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    for (final scope in [
      const FileScope.personal(),
      const FileScope.assistant(),
      for (final id in projectIds) FileScope.project(id),
    ]) {
      _trees[scope] = {for (final file in _fixtures(scope)) file.id: file};
    }
  }
  final _trees = <FileScope, Map<String, DemoFile>>{};
  final _trashed = <FileScope, Map<String, DemoFile>>{};
  final _plans = <String, FileOperationPlan>{};
  final DateTime Function() _now;
  int _serial = 0;
  static const _planLimit = 32;
  static const _entryLimit = 128;
  static const _planLifetime = Duration(minutes: 2);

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
    bool searchAllFolders = false,
    int limit = 20,
    FileSort sort = FileSort.nameAscending,
    FileGroup group = FileGroup.none,
  }) {
    final tree = _tree(scope);
    if (folderId != null && read(scope, folderId).kind != FileKind.folder) {
      throw const FilesException(FileFailure.notFound);
    }
    final needle = query.trim().toLowerCase();
    // Scope-wide search is an explicit, read-only name query, not an
    // unbounded recursive scan or a new grant. Never expand on empty input.
    if (searchAllFolders && needle.isEmpty) {
      throw const FilesException(FileFailure.invalidOperation);
    }
    final list =
        tree.values
            .where(
              (f) =>
                  (searchAllFolders || f.parentId == folderId) &&
                  f.name.toLowerCase().contains(needle),
            )
            .toList()
          ..sort((a, b) {
            final folderFirst = (a.kind == FileKind.folder ? 0 : 1).compareTo(
              b.kind == FileKind.folder ? 0 : 1,
            );
            if (folderFirst != 0) return folderFirst;
            final groupOrder = fileGroupKey(
              a,
              group,
            ).compareTo(fileGroupKey(b, group));
            if (groupOrder != 0) return groupOrder;
            final order = switch (sort) {
              FileSort.nameAscending => a.name.toLowerCase().compareTo(
                b.name.toLowerCase(),
              ),
              FileSort.nameDescending => b.name.toLowerCase().compareTo(
                a.name.toLowerCase(),
              ),
              FileSort.kind => a.kind.index.compareTo(b.kind.index),
              FileSort.newestRevision => b.revision.compareTo(a.revision),
            };
            if (order != 0) return order;
            final byName = a.name.compareTo(b.name);
            return byName != 0 ? byName : a.id.compareTo(b.id);
          });
    final items = list.take(limit.clamp(1, 200)).toList();
    return FilePage(
      items,
      list.length,
      folderTrails: searchAllFolders
          ? {for (final file in items) file.id: _folderTrail(scope, file, tree)}
          : const {},
    );
  }

  List<DemoFile> _folderTrail(
    FileScope scope,
    DemoFile file,
    Map<String, DemoFile> tree,
  ) {
    final trail = <DemoFile>[];
    final seen = <String>{file.id};
    var parent = file.parentId;
    while (parent != null) {
      final folder = tree[parent];
      if (!seen.add(parent) ||
          folder == null ||
          folder.scope != scope ||
          folder.kind != FileKind.folder ||
          trail.length >= _entryLimit) {
        throw const FilesException(FileFailure.invalidScope);
      }
      trail.add(folder);
      parent = folder.parentId;
    }
    return trail.reversed.toList();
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

  @override
  bool canManage(FileScope scope) =>
      _trees.containsKey(scope) && scope.origin != FileOrigin.personal;

  void _requireManagement(FileScope scope) {
    _tree(scope);
    if (!canManage(scope)) {
      throw const FilesException(FileFailure.protectedOriginal);
    }
  }

  Map<String, DemoFile> _trashTree(FileScope scope) =>
      _trashed.putIfAbsent(scope, () => {});

  @override
  List<DemoFile> destinations(FileScope scope) {
    _requireManagement(scope);
    final folders =
        _tree(scope).values
            .where((file) => file.kind == FileKind.folder)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    return List.unmodifiable(folders);
  }

  @override
  List<DemoFile> trash(FileScope scope) {
    _requireManagement(scope);
    final files = _trashTree(scope).values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return List.unmodifiable(files);
  }

  DemoFile _source(FileScope scope, String id, FileOperationKind kind) =>
      kind == FileOperationKind.restore
      ? _trashTree(scope)[id] ??
            (throw const FilesException(FileFailure.notFound))
      : read(scope, id);

  String? _checkDestination(
    DemoFile file,
    FileOperationKind kind,
    String? destination,
  ) {
    if (kind == FileOperationKind.trash) {
      if (destination != null) {
        throw const FilesException(FileFailure.invalidOperation);
      }
      return null;
    }
    final target = destination == null ? null : read(file.scope, destination);
    if (target != null && target.kind != FileKind.folder) {
      throw const FilesException(FileFailure.invalidOperation);
    }
    if (kind == FileOperationKind.move && destination == file.parentId) {
      throw const FilesException(FileFailure.invalidOperation);
    }
    final collision = _tree(file.scope).values.any(
      (other) =>
          other.parentId == destination &&
          other.name.toLowerCase() == file.name.toLowerCase(),
    );
    if (collision) throw const FilesException(FileFailure.collision);
    return target?.name;
  }

  @override
  FileOperationPlan preview(
    FileScope scope,
    String id,
    int expectedRevision,
    FileOperationKind kind, {
    String? destinationParentId,
  }) {
    _requireManagement(scope);
    final now = _now();
    _plans.removeWhere((_, plan) => !plan.expiresAt.isAfter(now));
    if (_plans.length >= _planLimit) {
      throw const FilesException(FileFailure.capacity);
    }
    final file = _source(scope, id, kind);
    if (file.kind == FileKind.folder) {
      throw const FilesException(FileFailure.invalidOperation);
    }
    if (file.revision != expectedRevision) {
      throw const FilesException(FileFailure.stale);
    }
    if (kind == FileOperationKind.restore && destinationParentId != null) {
      throw const FilesException(FileFailure.invalidOperation);
    }
    final destination = kind == FileOperationKind.restore
        ? file.parentId
        : destinationParentId;
    final destinationName = _checkDestination(file, kind, destination);
    final plan = FileOperationPlan(
      id: 'demo-plan-${++_serial}',
      scope: scope,
      kind: kind,
      sourceId: id,
      sourceRevision: expectedRevision,
      sourceName: file.name,
      originalParentId: file.parentId,
      destinationParentId: destination,
      destinationName: destinationName,
      expiresAt: now.add(_planLifetime),
    );
    _plans[plan.id] = plan;
    return plan;
  }

  DemoFile _relocated(DemoFile source, String? parent, {String? copyId}) =>
      DemoFile(
        scope: source.scope,
        id: copyId ?? source.id,
        name: source.name,
        kind: source.kind,
        parentId: parent,
        text: source.text,
        revision: copyId == null ? source.revision + 1 : 1,
      );

  @override
  FileOperationReceipt commit(FileOperationPlan plan) {
    _requireManagement(plan.scope);
    // Exact local instance, single decision; forged or repeated previews fail.
    if (!identical(_plans[plan.id], plan)) {
      throw const FilesException(FileFailure.stale);
    }
    _plans.remove(plan.id);
    if (!plan.expiresAt.isAfter(_now())) {
      throw const FilesException(FileFailure.expired);
    }
    final source = _source(plan.scope, plan.sourceId, plan.kind);
    if (source.revision != plan.sourceRevision ||
        source.parentId != plan.originalParentId ||
        source.name != plan.sourceName ||
        source.kind == FileKind.folder) {
      throw const FilesException(FileFailure.stale);
    }
    final destinationName = _checkDestination(
      source,
      plan.kind,
      plan.destinationParentId,
    );
    if (destinationName != plan.destinationName) {
      throw const FilesException(FileFailure.stale);
    }
    final tree = _tree(plan.scope);
    final trashTree = _trashTree(plan.scope);
    final DemoFile result;
    switch (plan.kind) {
      case FileOperationKind.copy:
        if (tree.length + trashTree.length >= _entryLimit) {
          throw const FilesException(FileFailure.capacity);
        }
        result = _relocated(
          source,
          plan.destinationParentId,
          copyId: 'demo-copy-${++_serial}',
        );
        tree[result.id] = result;
      case FileOperationKind.move:
        result = _relocated(source, plan.destinationParentId);
        tree[result.id] = result;
      case FileOperationKind.trash:
        result = _relocated(source, source.parentId);
        trashTree[result.id] = result;
        tree.remove(result.id);
      case FileOperationKind.restore:
        result = _relocated(source, source.parentId);
        tree[result.id] = result;
        trashTree.remove(result.id);
    }
    return FileOperationReceipt(planId: plan.id, kind: plan.kind, file: result);
  }

  @override
  void reject(FileOperationPlan plan) {
    if (identical(_plans[plan.id], plan)) _plans.remove(plan.id);
  }

  @override
  void clearPlans() => _plans.clear();
}
