import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/files.dart';

/// Session scoped; every lookup (including edits) rechecks repository membership.
/// Demo file-management capability is separate from the base file repository.
class FilesBloc extends Cubit<int> {
  FilesBloc(this.repository, {this.enableDemoManagement = false}) : super(0);
  final FileRepository repository;
  final bool enableDemoManagement;

  void _active() {
    if (isClosed) throw const FilesException(FileFailure.unavailable);
  }

  FilePage list(
    FileScope scope, {
    String? folderId,
    String query = '',
    bool searchAllFolders = false,
    int limit = 20,
    FileSort sort = FileSort.nameAscending,
    FileGroup group = FileGroup.none,
  }) {
    _active();
    final page = repository.list(
      scope,
      folderId: folderId,
      query: query,
      searchAllFolders: searchAllFolders,
      limit: limit,
      sort: sort,
      group: group,
    );
    if (searchAllFolders) {
      // Only a complete same-scope chain may be shown as a search result.
      // No fallback to a bare ID, another scope or a filesystem path.
      if (query.trim().isEmpty ||
          page.folderTrails.length != page.items.length) {
        throw const FilesException(FileFailure.invalidScope);
      }
      for (final file in page.items) {
        final trail = page.folderTrails[file.id];
        if (file.scope != scope || trail == null || trail.length > 128) {
          throw const FilesException(FileFailure.invalidScope);
        }
        String? parent;
        final seen = <String>{file.id};
        for (final entry in trail) {
          if (!seen.add(entry.id) ||
              entry.scope != scope ||
              entry.kind != FileKind.folder ||
              entry.parentId != parent) {
            throw const FilesException(FileFailure.invalidScope);
          }
          parent = entry.id;
        }
        if (file.parentId != parent) {
          throw const FilesException(FileFailure.invalidScope);
        }
      }
    }
    return page;
  }

  DemoFile read(FileScope scope, String id) {
    _active();
    return repository.read(scope, id);
  }

  DemoFile save(FileScope scope, String id, int revision, String text) {
    _active();
    final saved = repository.save(scope, id, revision, text);
    emit(state + 1);
    return saved;
  }

  DemoFileManagementRepository? get _management =>
      enableDemoManagement && repository is DemoFileManagementRepository
      ? repository as DemoFileManagementRepository
      : null;

  bool canManage(FileScope scope) =>
      !isClosed && (_management?.canManage(scope) ?? false);

  DemoFileManagementRepository _requireManagement() {
    _active();
    return _management ?? (throw const FilesException(FileFailure.unavailable));
  }

  List<DemoFile> destinations(FileScope scope) =>
      _requireManagement().destinations(scope);

  List<DemoFile> trash(FileScope scope) => _requireManagement().trash(scope);

  FileOperationPlan preview(
    DemoFile file,
    FileOperationKind kind, {
    String? destinationParentId,
  }) => _requireManagement().preview(
    file.scope,
    file.id,
    file.revision,
    kind,
    destinationParentId: destinationParentId,
  );

  FileOperationReceipt commit(FileOperationPlan plan) {
    final receipt = _requireManagement().commit(plan);
    emit(state + 1);
    return receipt;
  }

  void reject(FileOperationPlan plan) => _management?.reject(plan);

  @override
  Future<void> close() {
    _management?.clearPlans();
    return super.close();
  }
}
