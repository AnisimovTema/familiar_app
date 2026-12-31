import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/project_organizer_read.dart';

enum ProjectOrganizerStage { idle, loading, paging, ready, error }

class ProjectOrganizerCollection {
  ProjectOrganizerCollection({
    this.stage = ProjectOrganizerStage.idle,
    List<ProjectOrganizerRecord> items = const [],
    this.nextCursor,
    this.assignee,
    this.failure,
  }) : items = List.unmodifiable(items);
  final ProjectOrganizerStage stage;
  final List<ProjectOrganizerRecord> items;
  final String? nextCursor;
  final ProjectOrganizerAssignee? assignee;
  final ProjectOrganizerFailureKind? failure;
}

class ProjectOrganizerDetail {
  ProjectOrganizerDetail({
    this.stage = ProjectOrganizerStage.idle,
    this.item,
    List<ProjectOrganizerRecord> children = const [],
    this.nextCursor,
    this.failure,
  }) : children = List.unmodifiable(children);
  final ProjectOrganizerStage stage;
  final ProjectOrganizerRecord? item;
  final List<ProjectOrganizerRecord> children;
  final String? nextCursor;
  final ProjectOrganizerFailureKind? failure;
}

class ProjectOrganizerReadState {
  ProjectOrganizerReadState({
    this.revoked = false,
    Map<ProjectOrganizerKind, ProjectOrganizerCollection> collections =
        const {},
    Map<ProjectOrganizerKey, ProjectOrganizerDetail> details = const {},
  }) : collections = Map.unmodifiable(collections),
       details = Map.unmodifiable(details);
  final bool revoked;
  final Map<ProjectOrganizerKind, ProjectOrganizerCollection> collections;
  final Map<ProjectOrganizerKey, ProjectOrganizerDetail> details;
  ProjectOrganizerCollection collection(ProjectOrganizerKind kind) =>
      collections[kind] ?? ProjectOrganizerCollection();
  ProjectOrganizerRecord? find(ProjectOrganizerKey key) {
    for (final row in collection(key.kind).items) {
      if (row.key == key) return row;
    }
    return null;
  }
}

/// Explicit test injection mapping, not a discovery mechanism or Core grant.
/// Never infer a numeric Core project identity from a demo title/chat/index.
class ProjectOrganizerFixtureAccess {
  ProjectOrganizerFixtureAccess(Map<String, ProjectOrganizerReadBloc> mapping)
    : _mapping = Map.unmodifiable(mapping) {
    final ids = mapping.values.map((bloc) => bloc.scope.projectId).toSet();
    if (mapping.keys.any((id) => id.isEmpty) ||
        ids.length != mapping.length ||
        mapping.values.any((bloc) => !bloc.scope.valid)) {
      throw ArgumentError('Invalid explicit fixture project mapping');
    }
  }
  final Map<String, ProjectOrganizerReadBloc> _mapping;
  String? _appSessionId;
  bool _blocked = false;

  /// Bind the whole explicitly injected map as soon as the authenticated
  /// workspace is visible, not merely the first project opened. Otherwise
  /// an unopened project fixture could follow into a later app session.
  bool observeAppSession(String? sessionId) {
    if (_blocked ||
        sessionId == null ||
        sessionId.isEmpty ||
        (_appSessionId != null && _appSessionId != sessionId)) {
      _blocked = true;
      return false;
    }
    _appSessionId = sessionId;
    return true;
  }

  ProjectOrganizerReadBloc? forProject(
    String localProjectKey, {
    String? appSessionId,
  }) {
    final bloc = _mapping[localProjectKey];
    if (bloc == null) return null;
    if (_blocked ||
        ((_appSessionId != null || appSessionId != null) &&
            !observeAppSession(appSessionId))) {
      // Called only on an explicit project navigation, not during build.
      bloc.bindAppSession(null);
    }
    return bloc;
  }
}

class ProjectOrganizerReadBloc extends Cubit<ProjectOrganizerReadState> {
  ProjectOrganizerReadBloc(this.repository, this.scope)
    : super(ProjectOrganizerReadState()) {
    _invalidations = repository.invalidatedScopes.listen((changed) {
      if (changed == scope && !isClosed) _revoke();
    });
  }
  final ProjectOrganizerReadRepository repository;
  final ProjectOrganizerScope scope;
  static const topKinds = [
    ProjectOrganizerKind.goal,
    ProjectOrganizerKind.task,
  ];
  static const pageSize = 20, maxVisible = 1000;
  late final StreamSubscription<ProjectOrganizerScope> _invalidations;
  Object? _stamp;
  int _epoch = 0, _serial = 0;
  final _requests = <Object, int>{};
  final _filters = <ProjectOrganizerKind, ProjectOrganizerAssignee?>{};
  String? _appSessionId;
  bool _appSessionBlocked = false, _appViewOpen = false;

  /// Additional view lifetime fence only, never Core owner proof or grant.
  bool bindAppSession(String? sessionId) {
    if (isClosed) return false;
    if (_appSessionBlocked ||
        sessionId == null ||
        sessionId.isEmpty ||
        (_appSessionId != null && _appSessionId != sessionId)) {
      _appSessionBlocked = true;
      _appViewOpen = false;
      _revoke();
      return false;
    }
    _appSessionId = sessionId;
    _appViewOpen = true;
    return true;
  }

  void clearVisible() {
    if (isClosed) return;
    _epoch++;
    _stamp = null;
    _appViewOpen = false;
    _requests.clear();
    _filters.clear();
    emit(
      ProjectOrganizerReadState(revoked: state.revoked || _appSessionBlocked),
    );
  }

  void _revoke() {
    _epoch++;
    _stamp = null;
    _requests.clear();
    _filters.clear();
    emit(ProjectOrganizerReadState(revoked: true));
  }

  Future<void> refresh() async {
    if (isClosed) return;
    if (_appSessionBlocked) {
      _revoke();
      return;
    }
    if (_appSessionId != null && !_appViewOpen) return;
    final stamp = repository.scopeStamp(scope);
    if (stamp == null) {
      _revoke();
      return;
    }
    _epoch++;
    _requests.clear();
    _stamp = stamp;
    emit(ProjectOrganizerReadState());
    await Future.wait([
      for (final kind in topKinds) _load(stamp, kind, null, const []),
    ]);
  }

  bool _current(Object stamp, int epoch, Object key, int request) {
    if (isClosed ||
        _epoch != epoch ||
        _requests[key] != request ||
        _stamp != stamp) {
      return false;
    }
    if (repository.scopeStamp(scope) != stamp) {
      _revoke();
      return false;
    }
    return true;
  }

  int _next(Object key) => _requests[key] = ++_serial;
  Future<void> more(ProjectOrganizerKind kind) async {
    if (!topKinds.contains(kind)) return;
    final collection = state.collection(kind), stamp = _stamp;
    if (isClosed ||
        state.revoked ||
        stamp == null ||
        collection.stage != ProjectOrganizerStage.ready ||
        collection.nextCursor == null ||
        collection.items.length >= maxVisible) {
      return;
    }
    if (repository.scopeStamp(scope) != stamp) {
      _revoke();
      return;
    }
    await _load(stamp, kind, collection.nextCursor, collection.items);
  }

  Future<void> setAssignee(
    ProjectOrganizerKind kind,
    ProjectOrganizerAssignee? assignee,
  ) async {
    final stamp = _stamp;
    if (isClosed ||
        state.revoked ||
        stamp == null ||
        !topKinds.contains(kind) ||
        _filters[kind] == assignee) {
      return;
    }
    if (repository.scopeStamp(scope) != stamp) {
      _revoke();
      return;
    }
    _filters[kind] = assignee;
    _dropDetailRequests(kind);
    emit(
      ProjectOrganizerReadState(
        collections: {...state.collections}..remove(kind),
        details: {
          for (final entry in state.details.entries)
            if (entry.key.kind != kind) entry.key: entry.value,
        },
      ),
    );
    await _load(stamp, kind, null, const []);
  }

  void _dropDetailRequests(ProjectOrganizerKind kind) {
    for (final key
        in _requests.keys
            .whereType<ProjectOrganizerKey>()
            .where((key) => key.kind == kind)
            .toList()) {
      _requests.remove(key);
    }
  }

  void _collection(
    ProjectOrganizerKind kind,
    ProjectOrganizerCollection value,
  ) => emit(
    ProjectOrganizerReadState(
      collections: {...state.collections, kind: value},
      details: state.details,
    ),
  );
  void _detail(ProjectOrganizerKey key, ProjectOrganizerDetail value) => emit(
    ProjectOrganizerReadState(
      collections: state.collections,
      details: {...state.details, key: value},
    ),
  );
  bool _validPage(
    ProjectOrganizerPage page,
    ProjectOrganizerKind kind,
    String? cursor,
    int limit,
    List<ProjectOrganizerRecord> prior, {
    String? parentId,
    ProjectOrganizerAssignee? assignee,
  }) {
    if (page.scope != scope ||
        page.kind != kind ||
        page.cursor != cursor ||
        page.limit != limit ||
        page.parentId != parentId ||
        page.assignee != assignee ||
        page.status != null ||
        page.items.length > limit ||
        (page.hasMore &&
            (page.items.length != limit ||
                page.items.isEmpty ||
                page.nextCursor != page.items.last.id))) {
      return false;
    }
    String? last = cursor;
    final ids = prior.map((row) => row.id).toSet();
    for (final row in page.items) {
      if (!row.valid ||
          row.scope != scope ||
          row.kind != kind ||
          (last != null && row.id.compareTo(last) <= 0) ||
          !ids.add(row.id) ||
          (assignee != null && row.assignee != assignee) ||
          (parentId != null &&
              (kind == ProjectOrganizerKind.task ? row.goalId : row.taskId) !=
                  parentId)) {
        return false;
      }
      last = row.id;
    }
    return true;
  }

  Future<void> _load(
    Object stamp,
    ProjectOrganizerKind kind,
    String? cursor,
    List<ProjectOrganizerRecord> prior,
  ) async {
    final epoch = _epoch,
        request = _next(kind),
        assignee = _filters[kind],
        limit = (maxVisible - prior.length).clamp(1, pageSize);
    _collection(
      kind,
      ProjectOrganizerCollection(
        stage: cursor == null
            ? ProjectOrganizerStage.loading
            : ProjectOrganizerStage.paging,
        items: prior,
        assignee: assignee,
      ),
    );
    try {
      final page = await repository.load(
        scope,
        kind,
        cursor: cursor,
        limit: limit,
        assignee: assignee,
      );
      if (!_current(stamp, epoch, kind, request)) return;
      if (!_validPage(page, kind, cursor, limit, prior, assignee: assignee)) {
        throw const ProjectOrganizerFailure(
          ProjectOrganizerFailureKind.malformed,
        );
      }
      _collection(
        kind,
        ProjectOrganizerCollection(
          stage: ProjectOrganizerStage.ready,
          items: [...prior, ...page.items],
          nextCursor: page.nextCursor,
          assignee: assignee,
        ),
      );
    } on ProjectOrganizerFailure catch (error) {
      if (_current(stamp, epoch, kind, request)) {
        _failCollection(kind, error.kind);
      }
    } catch (_) {
      if (_current(stamp, epoch, kind, request)) {
        _failCollection(kind, ProjectOrganizerFailureKind.unavailable);
      }
    }
  }

  bool _isRevocation(ProjectOrganizerFailureKind kind) =>
      kind == ProjectOrganizerFailureKind.revoked ||
      kind == ProjectOrganizerFailureKind.invalidScope;
  void _failCollection(
    ProjectOrganizerKind kind,
    ProjectOrganizerFailureKind failure,
  ) {
    if (_isRevocation(failure)) {
      _revoke();
      return;
    }
    _requests.remove(kind);
    _dropDetailRequests(kind);
    emit(
      ProjectOrganizerReadState(
        collections: {
          ...state.collections,
          kind: ProjectOrganizerCollection(
            stage: ProjectOrganizerStage.error,
            failure: failure,
            assignee: _filters[kind],
          ),
        },
        details: {
          for (final entry in state.details.entries)
            if (entry.key.kind != kind) entry.key: entry.value,
        },
      ),
    );
  }

  Future<void> loadDetail(ProjectOrganizerKey key) async {
    final prior = state.find(key), stamp = _stamp;
    if (isClosed ||
        state.revoked ||
        prior == null ||
        stamp == null ||
        !topKinds.contains(key.kind)) {
      return;
    }
    if (repository.scopeStamp(scope) != stamp) {
      _revoke();
      return;
    }
    final epoch = _epoch, request = _next(key);
    _detail(key, ProjectOrganizerDetail(stage: ProjectOrganizerStage.loading));
    try {
      final item = await repository.detail(scope, key);
      if (!_current(stamp, epoch, key, request)) return;
      if (!item.valid || item.scope != scope || item.key != key) {
        throw const ProjectOrganizerFailure(
          ProjectOrganizerFailureKind.malformed,
        );
      }
      // Progress is a fresh read snapshot independent of the business revision.
      if (!item.sameBusinessRecord(prior)) {
        throw const ProjectOrganizerFailure(ProjectOrganizerFailureKind.stale);
      }
      await _loadChildren(stamp, epoch, key, request, item, null, const []);
    } on ProjectOrganizerFailure catch (error) {
      if (_current(stamp, epoch, key, request)) _failDetail(key, error.kind);
    } catch (_) {
      if (_current(stamp, epoch, key, request)) {
        _failDetail(key, ProjectOrganizerFailureKind.unavailable);
      }
    }
  }

  Future<void> moreChildren(ProjectOrganizerKey key) async {
    final detail = state.details[key], stamp = _stamp;
    if (isClosed ||
        state.revoked ||
        stamp == null ||
        detail == null ||
        detail.stage != ProjectOrganizerStage.ready ||
        detail.item == null ||
        detail.nextCursor == null ||
        detail.children.length >= maxVisible) {
      return;
    }
    if (repository.scopeStamp(scope) != stamp) {
      _revoke();
      return;
    }
    await _loadChildren(
      stamp,
      _epoch,
      key,
      _next(key),
      detail.item!,
      detail.nextCursor,
      detail.children,
    );
  }

  Future<void> _loadChildren(
    Object stamp,
    int epoch,
    ProjectOrganizerKey key,
    int request,
    ProjectOrganizerRecord item,
    String? cursor,
    List<ProjectOrganizerRecord> prior,
  ) async {
    final kind = key.kind == ProjectOrganizerKind.goal
            ? ProjectOrganizerKind.task
            : ProjectOrganizerKind.subtask,
        limit = (maxVisible - prior.length).clamp(1, pageSize);
    _detail(
      key,
      ProjectOrganizerDetail(
        stage: cursor == null
            ? ProjectOrganizerStage.loading
            : ProjectOrganizerStage.paging,
        item: item,
        children: prior,
      ),
    );
    try {
      final page = await repository.load(
        scope,
        kind,
        parentId: key.id,
        cursor: cursor,
        limit: limit,
      );
      if (!_current(stamp, epoch, key, request)) return;
      if (!_validPage(page, kind, cursor, limit, prior, parentId: key.id)) {
        throw const ProjectOrganizerFailure(
          ProjectOrganizerFailureKind.malformed,
        );
      }
      if (kind == ProjectOrganizerKind.subtask &&
          page.items.any(
            (row) =>
                row.inheritedAssignee != item.assignee ||
                row.parentRevision != item.revision,
          )) {
        throw const ProjectOrganizerFailure(ProjectOrganizerFailureKind.stale);
      }
      final children = [...prior, ...page.items];
      // Different HTTP reads may observe a concurrent child update. A count
      // mismatch is stale/reload, not fabricated progress or immutable rev.
      if (!page.hasMore && !_countsMatch(item.progress!, children)) {
        throw const ProjectOrganizerFailure(ProjectOrganizerFailureKind.stale);
      }
      final collection = state.collection(key.kind);
      emit(
        ProjectOrganizerReadState(
          collections: {
            ...state.collections,
            key.kind: ProjectOrganizerCollection(
              stage: collection.stage,
              items: [
                for (final row in collection.items) row.key == key ? item : row,
              ],
              nextCursor: collection.nextCursor,
              assignee: collection.assignee,
              failure: collection.failure,
            ),
          },
          details: {
            ...state.details,
            key: ProjectOrganizerDetail(
              stage: ProjectOrganizerStage.ready,
              item: item,
              children: children,
              nextCursor: page.nextCursor,
            ),
          },
        ),
      );
    } on ProjectOrganizerFailure catch (error) {
      if (_current(stamp, epoch, key, request)) _failDetail(key, error.kind);
    } catch (_) {
      if (_current(stamp, epoch, key, request)) {
        _failDetail(key, ProjectOrganizerFailureKind.unavailable);
      }
    }
  }

  bool _countsMatch(
    ProjectOrganizerProgress p,
    List<ProjectOrganizerRecord> rows,
  ) {
    int count(ProjectOrganizerStatus status) =>
        rows.where((row) => row.status == status).length;
    return rows.length == p.total &&
        count(ProjectOrganizerStatus.todo) == p.todo &&
        count(ProjectOrganizerStatus.doing) == p.doing &&
        count(ProjectOrganizerStatus.blocked) == p.blocked &&
        count(ProjectOrganizerStatus.done) == p.done &&
        count(ProjectOrganizerStatus.cancelled) == p.cancelled;
  }

  void _failDetail(
    ProjectOrganizerKey key,
    ProjectOrganizerFailureKind failure,
  ) {
    if (_isRevocation(failure)) {
      _revoke();
      return;
    }
    if (failure == ProjectOrganizerFailureKind.stale ||
        failure == ProjectOrganizerFailureKind.notFound) {
      _failCollection(key.kind, failure);
      return;
    }
    _detail(
      key,
      ProjectOrganizerDetail(
        stage: ProjectOrganizerStage.error,
        failure: failure,
      ),
    );
  }

  @override
  Future<void> close() async {
    _epoch++;
    _stamp = null;
    _appViewOpen = false;
    _requests.clear();
    _filters.clear();
    await _invalidations.cancel();
    await super.close();
  }
}
