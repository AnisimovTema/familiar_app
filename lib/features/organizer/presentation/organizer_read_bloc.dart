import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/organizer_read.dart';

enum OrganizerReadStage { idle, loading, ready, paging, error }

class OrganizerReadCollection {
  OrganizerReadCollection({
    this.stage = OrganizerReadStage.idle,
    List<OrganizerReadItem> items = const [],
    this.nextCursor,
    this.ownerFilter,
    this.failure,
  }) : items = List.unmodifiable(items);
  final OrganizerReadStage stage;
  final List<OrganizerReadItem> items;
  final int? nextCursor;
  final OrganizerReadOwner? ownerFilter;
  bool get hasMore => nextCursor != null;
  final OrganizerReadFailureKind? failure;
}

class OrganizerReadDetail {
  OrganizerReadDetail({
    this.stage = OrganizerReadStage.idle,
    this.item,
    List<OrganizerReadChild> children = const [],
    this.nextCursor,
    this.failure,
  }) : children = List.unmodifiable(children);
  final OrganizerReadStage stage;
  final OrganizerReadItem? item;
  final List<OrganizerReadChild> children;
  final int? nextCursor;
  bool get hasMore => nextCursor != null;
  final OrganizerReadFailureKind? failure;
}

class OrganizerReadState {
  OrganizerReadState({
    this.revoked = false,
    Map<OrganizerReadKind, OrganizerReadCollection> collections = const {},
    Map<OrganizerReadKey, OrganizerReadDetail> details = const {},
  }) : collections = Map.unmodifiable(collections),
       details = Map.unmodifiable(details);
  final bool revoked;
  final Map<OrganizerReadKind, OrganizerReadCollection> collections;
  final Map<OrganizerReadKey, OrganizerReadDetail> details;
  OrganizerReadCollection collection(OrganizerReadKind kind) =>
      collections[kind] ?? OrganizerReadCollection();
  OrganizerReadItem? find(OrganizerReadKey key) {
    for (final item in collection(key.kind).items) {
      if (item.key == key) return item;
    }
    return null;
  }
}

class OrganizerReadBloc extends Cubit<OrganizerReadState> {
  OrganizerReadBloc(this.repository, this.scope) : super(OrganizerReadState()) {
    _invalidations = repository.invalidatedScopes.listen((changed) {
      if (changed == scope && !isClosed) _revoke();
    });
  }
  final OrganizerReadRepository repository;
  final OrganizerReadScope scope;
  static const pageSize = 20;
  static const maxVisible = 1000;
  late final StreamSubscription<OrganizerReadScope> _invalidations;
  Object? _stamp;
  int _epoch = 0;
  final _requests = <Object, int>{};
  final _filters = <OrganizerReadKind, OrganizerReadOwner?>{};

  String? _appSessionId;
  bool _appSessionBlocked = false;
  bool _appViewOpen = false;

  /// Observe the app identity before any route is opened. Initial signed-out
  /// state does not consume an injected fixture; losing a bound identity does.
  /// This UI fence never grants access to Core.
  void observeAppSession(String? sessionId) {
    if (isClosed || _appSessionBlocked) return;
    if (_appSessionId == null && (sessionId == null || sessionId.isEmpty)) {
      return;
    }
    if (sessionId == null ||
        sessionId.isEmpty ||
        (_appSessionId != null && _appSessionId != sessionId)) {
      _appSessionBlocked = true;
      _appViewOpen = false;
      _revoke();
      return;
    }
    if (_appSessionId == null) {
      _appSessionId = sessionId;
      clearVisible();
    }
  }

  /// Explicitly open a view in the previously observed app session.
  bool bindAppSession(String? sessionId) {
    if (isClosed) return false;
    observeAppSession(sessionId);
    if (_appSessionBlocked || sessionId == null || sessionId.isEmpty) {
      _appSessionBlocked = true;
      _appViewOpen = false;
      _revoke();
      return false;
    }
    _appViewOpen = true;
    return true;
  }

  /// Clear lists, nested details, filters and outstanding response authority
  /// when the route leaves or is removed by the auth gate. A bound provider
  /// cannot refresh until the same app session explicitly opens a new view.
  void clearVisible() {
    if (isClosed) return;
    _epoch++;
    _stamp = null;
    _appViewOpen = false;
    _requests.clear();
    _filters.clear();
    emit(OrganizerReadState(revoked: state.revoked || _appSessionBlocked));
  }

  void _revoke() {
    _epoch++;
    _stamp = null;
    _requests.clear();
    _filters.clear();
    emit(OrganizerReadState(revoked: true));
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
    emit(OrganizerReadState());
    await Future.wait([
      for (final kind in OrganizerReadKind.values)
        _load(stamp, kind, null, const []),
    ]);
  }

  Future<void> more(OrganizerReadKind kind) async {
    final collection = state.collection(kind);
    if (isClosed ||
        state.revoked ||
        collection.stage != OrganizerReadStage.ready ||
        !collection.hasMore ||
        collection.items.length >= maxVisible) {
      return;
    }
    final stamp = _stamp;
    if (stamp == null || repository.scopeStamp(scope) != stamp) {
      _revoke();
      return;
    }
    await _load(stamp, kind, collection.nextCursor, collection.items);
  }

  Future<void> setOwnerFilter(
    OrganizerReadKind kind,
    OrganizerReadOwner? filter,
  ) async {
    if (isClosed ||
        state.revoked ||
        !repository.ownershipAvailable ||
        _filters[kind] == filter) {
      return;
    }
    final stamp = _stamp;
    if (stamp == null || repository.scopeStamp(scope) != stamp) {
      _revoke();
      return;
    }
    _filters[kind] = filter;
    for (final key
        in _requests.keys
            .whereType<OrganizerReadKey>()
            .where((k) => k.kind == kind)
            .toList()) {
      _requests.remove(key);
    }
    emit(
      OrganizerReadState(
        collections: {...state.collections}..remove(kind),
        details: {
          for (final entry in state.details.entries)
            if (entry.key.kind != kind) entry.key: entry.value,
        },
      ),
    );
    await _load(stamp, kind, null, const []);
  }

  bool _current(Object stamp, int epoch, Object key, int request) {
    if (isClosed ||
        epoch != _epoch ||
        request != _requests[key] ||
        _stamp != stamp) {
      return false;
    }
    if (repository.scopeStamp(scope) != stamp) {
      _revoke();
      return false;
    }
    return true;
  }

  int _next(Object key) => _requests[key] = (_requests[key] ?? 0) + 1;
  bool _valid(OrganizerReadItem item, OrganizerReadKind kind) =>
      item.scope == scope &&
      (repository.ownershipAvailable
          ? item.ownership?.validFor(scope, item.revision) == true
          : item.ownership == null) &&
      item.kind == kind &&
      item.id > 0 &&
      item.ref.isNotEmpty &&
      item.title.trim().isNotEmpty &&
      item.revision > 0 &&
      !item.updatedAt.isBefore(item.createdAt) &&
      validOrganizerStatus(kind, item.status) &&
      item.progress.valid &&
      (item.goalId == null ||
          (kind == OrganizerReadKind.task && item.goalId! > 0));
  bool _validCursor(
    List<int> ids,
    int? cursor,
    int? next,
    bool more,
    int limit, {
    bool ascending = false,
  }) {
    if (ids.length > limit ||
        (more && ids.length != limit) ||
        (more != (next != null)) ||
        (next != null && (ids.isEmpty || next != ids.last))) {
      return false;
    }
    int? previous = cursor;
    for (final id in ids) {
      if (id < 1 ||
          (previous != null && (ascending ? id <= previous : id >= previous))) {
        return false;
      }
      previous = id;
    }
    return true;
  }

  void _collection(
    OrganizerReadKind kind,
    OrganizerReadCollection collection,
  ) => emit(
    OrganizerReadState(
      collections: {...state.collections, kind: collection},
      details: state.details,
    ),
  );
  void _detail(OrganizerReadKey key, OrganizerReadDetail detail) => emit(
    OrganizerReadState(
      collections: state.collections,
      details: {...state.details, key: detail},
    ),
  );

  Future<void> _load(
    Object stamp,
    OrganizerReadKind kind,
    int? cursor,
    List<OrganizerReadItem> prior,
  ) async {
    final ownerFilter = _filters[kind];
    final epoch = _epoch,
        request = _next(kind),
        limit = (maxVisible - prior.length).clamp(1, pageSize);
    _collection(
      kind,
      OrganizerReadCollection(
        stage: cursor == null
            ? OrganizerReadStage.loading
            : OrganizerReadStage.paging,
        items: prior,
        ownerFilter: ownerFilter,
      ),
    );
    try {
      final page = await repository.load(
        scope,
        kind,
        cursor: cursor,
        ownerFilter: ownerFilter,
        limit: limit,
      );
      if (!_current(stamp, epoch, kind, request)) return;
      final ids = prior.map((i) => i.id).toSet();
      if (page.scope != scope ||
          page.kind != kind ||
          page.ownerFilter != ownerFilter ||
          page.cursor != cursor ||
          page.limit != limit ||
          !_validCursor(
            page.items.map((i) => i.id).toList(),
            cursor,
            page.nextCursor,
            page.hasMore,
            limit,
          ) ||
          page.items.any(
            (i) =>
                !_valid(i, kind) ||
                (ownerFilter != null && i.owner != ownerFilter) ||
                !ids.add(i.id),
          )) {
        throw const OrganizerReadFailure(OrganizerReadFailureKind.malformed);
      }
      _collection(
        kind,
        OrganizerReadCollection(
          stage: OrganizerReadStage.ready,
          items: [...prior, ...page.items],
          nextCursor: page.nextCursor,
          ownerFilter: ownerFilter,
        ),
      );
    } on OrganizerReadFailure catch (failure) {
      if (!_current(stamp, epoch, kind, request)) return;
      if (failure.kind == OrganizerReadFailureKind.revoked ||
          failure.kind == OrganizerReadFailureKind.invalidScope) {
        _revoke();
        return;
      }
      _collectionFailure(kind, failure.kind);
    } catch (_) {
      if (_current(stamp, epoch, kind, request)) {
        _collectionFailure(kind, OrganizerReadFailureKind.unavailable);
      }
    }
  }

  void _collectionFailure(
    OrganizerReadKind kind,
    OrganizerReadFailureKind failure,
  ) {
    // Drop both rows and detail of failed collection. Retire queued detail requests.
    _requests.remove(kind);
    for (final key
        in _requests.keys
            .whereType<OrganizerReadKey>()
            .where((k) => k.kind == kind)
            .toList()) {
      _requests.remove(key);
    }
    emit(
      OrganizerReadState(
        collections: {
          ...state.collections,
          kind: OrganizerReadCollection(
            stage: OrganizerReadStage.error,
            failure: failure,
            ownerFilter: _filters[kind],
          ),
        },
        details: {
          for (final entry in state.details.entries)
            if (entry.key.kind != kind) entry.key: entry.value,
        },
      ),
    );
  }

  Future<void> loadDetail(OrganizerReadKey key) async {
    final prior = state.find(key), stamp = _stamp;
    if (isClosed || state.revoked || prior == null || stamp == null) return;
    if (repository.scopeStamp(scope) != stamp) {
      _revoke();
      return;
    }
    final epoch = _epoch, request = _next(key);
    _detail(key, OrganizerReadDetail(stage: OrganizerReadStage.loading));
    try {
      final item = await repository.detail(scope, key);
      if (!_current(stamp, epoch, key, request)) return;
      if (!_valid(item, key.kind) || item.key != key || item.ref != prior.ref) {
        throw const OrganizerReadFailure(OrganizerReadFailureKind.malformed);
      }
      if (item.revision != prior.revision ||
          item.title != prior.title ||
          item.status != prior.status ||
          item.ownership != prior.ownership ||
          item.progress != prior.progress) {
        throw const OrganizerReadFailure(OrganizerReadFailureKind.stale);
      }
      await _loadChildren(stamp, epoch, key, request, item, null, const []);
    } on OrganizerReadFailure catch (failure) {
      if (_current(stamp, epoch, key, request)) {
        _detailFailure(key, failure.kind);
      }
    } catch (_) {
      if (_current(stamp, epoch, key, request)) {
        _detailFailure(key, OrganizerReadFailureKind.unavailable);
      }
    }
  }

  Future<void> moreChildren(OrganizerReadKey key) async {
    final detail = state.details[key], stamp = _stamp;
    if (isClosed ||
        state.revoked ||
        detail == null ||
        detail.stage != OrganizerReadStage.ready ||
        !detail.hasMore ||
        detail.item == null ||
        detail.children.length >= maxVisible ||
        stamp == null) {
      return;
    }
    if (repository.scopeStamp(scope) != stamp) {
      _revoke();
      return;
    }
    final epoch = _epoch, request = _next(key);
    await _loadChildren(
      stamp,
      epoch,
      key,
      request,
      detail.item!,
      detail.nextCursor,
      detail.children,
    );
  }

  Future<void> _loadChildren(
    Object stamp,
    int epoch,
    OrganizerReadKey key,
    int request,
    OrganizerReadItem item,
    int? cursor,
    List<OrganizerReadChild> prior,
  ) async {
    final limit = (maxVisible - prior.length).clamp(1, pageSize);
    _detail(
      key,
      OrganizerReadDetail(
        stage: cursor == null
            ? OrganizerReadStage.loading
            : OrganizerReadStage.paging,
        item: item,
        children: prior,
      ),
    );
    try {
      final page = await repository.children(
        scope,
        key,
        cursor: cursor,
        limit: limit,
      );
      if (!_current(stamp, epoch, key, request)) return;
      final ids = prior.map((i) => i.id).toSet();
      if (page.scope != scope ||
          page.parent != key ||
          page.cursor != cursor ||
          page.limit != limit ||
          !_validCursor(
            page.items.map((i) => i.id).toList(),
            cursor,
            page.nextCursor,
            page.hasMore,
            limit,
            ascending: key.kind == OrganizerReadKind.task,
          ) ||
          page.items.any(
            (i) =>
                i.id < 1 ||
                i.revision < 1 ||
                i.ref.isEmpty ||
                i.title.trim().isEmpty ||
                !validOrganizerStatus(OrganizerReadKind.task, i.status) ||
                ((repository.ownershipAvailable &&
                        key.kind == OrganizerReadKind.goal)
                    ? i.ownership?.validFor(scope, i.revision) != true
                    : i.ownership != null) ||
                !ids.add(i.id),
          )) {
        throw const OrganizerReadFailure(OrganizerReadFailureKind.malformed);
      }
      if (page.parentRevision != item.revision ||
          page.parentState != item.status ||
          page.parentOwnership != item.ownership ||
          page.progress != item.progress) {
        throw const OrganizerReadFailure(OrganizerReadFailureKind.stale);
      }
      final children = [...prior, ...page.items];
      if (!page.hasMore &&
          (children.length != item.progress.total ||
              children
                      .where((i) => i.status == OrganizerReadStatus.done)
                      .length !=
                  item.progress.done ||
              children
                      .where((i) => i.status == OrganizerReadStatus.cancelled)
                      .length !=
                  item.progress.cancelled ||
              children
                      .where((i) => i.status == OrganizerReadStatus.todo)
                      .length !=
                  item.progress.todo ||
              children
                      .where((i) => i.status == OrganizerReadStatus.doing)
                      .length !=
                  item.progress.doing ||
              children
                      .where((i) => i.status == OrganizerReadStatus.blocked)
                      .length !=
                  item.progress.blocked)) {
        throw const OrganizerReadFailure(OrganizerReadFailureKind.stale);
      }
      _detail(
        key,
        OrganizerReadDetail(
          stage: OrganizerReadStage.ready,
          item: item,
          children: children,
          nextCursor: page.nextCursor,
        ),
      );
    } on OrganizerReadFailure catch (failure) {
      if (_current(stamp, epoch, key, request)) {
        _detailFailure(key, failure.kind);
      }
    } catch (_) {
      if (_current(stamp, epoch, key, request)) {
        _detailFailure(key, OrganizerReadFailureKind.unavailable);
      }
    }
  }

  void _detailFailure(OrganizerReadKey key, OrganizerReadFailureKind failure) {
    if (failure == OrganizerReadFailureKind.revoked ||
        failure == OrganizerReadFailureKind.invalidScope) {
      _revoke();
      return;
    }
    if (failure == OrganizerReadFailureKind.stale ||
        failure == OrganizerReadFailureKind.notFound) {
      _collectionFailure(key.kind, failure);
      return;
    }
    _detail(
      key,
      OrganizerReadDetail(stage: OrganizerReadStage.error, failure: failure),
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
    return super.close();
  }
}
