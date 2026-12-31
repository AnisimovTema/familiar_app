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
    int limit = 20,
    FileSort sort = FileSort.nameAscending,
    FileGroup group = FileGroup.none,
  }) {
    _active();
    return repository.list(
      scope,
      folderId: folderId,
      query: query,
      limit: limit,
      sort: sort,
      group: group,
    );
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
