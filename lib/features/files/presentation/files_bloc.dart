import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/files.dart';

/// Session scoped; every lookup (including edits) rechecks repository membership.
class FilesBloc extends Cubit<int> {
  FilesBloc(this.repository) : super(0);
  final FileRepository repository;
  FilePage list(
    FileScope scope, {
    String? folderId,
    String query = '',
    int limit = 20,
  }) => repository.list(scope, folderId: folderId, query: query, limit: limit);
  DemoFile read(FileScope scope, String id) => repository.read(scope, id);
  DemoFile save(FileScope scope, String id, int revision, String text) {
    if (isClosed) throw const FilesException(FileFailure.unavailable);
    final saved = repository.save(scope, id, revision, text);
    emit(state + 1);
    return saved;
  }
}
