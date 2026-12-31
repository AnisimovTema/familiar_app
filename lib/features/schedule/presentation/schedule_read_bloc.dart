import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/schedule.dart';
import '../domain/schedule_read.dart';

enum ScheduleReadStage { idle, loading, paging, ready, error }

class ScheduleReadCollection {
  ScheduleReadCollection({
    this.stage = ScheduleReadStage.idle,
    List<ScheduleReadItem> items = const [],
    this.nextCursor,
    this.failure,
  }) : items = List.unmodifiable(items);
  final ScheduleReadStage stage;
  final List<ScheduleReadItem> items;
  final String? nextCursor;
  final ScheduleReadFailureKind? failure;
}

class ScheduleReadState {
  ScheduleReadState({
    this.revoked = false,
    Map<ScheduleKind, ScheduleReadCollection> collections = const {},
  }) : collections = Map.unmodifiable(collections);
  final bool revoked;
  final Map<ScheduleKind, ScheduleReadCollection> collections;
  ScheduleReadCollection collection(ScheduleKind kind) =>
      collections[kind] ?? ScheduleReadCollection();
}

class ScheduleReadBloc extends Cubit<ScheduleReadState> {
  ScheduleReadBloc(this.repository, this.scope) : super(ScheduleReadState()) {
    _invalidations = repository.invalidatedScopes.listen((changed) {
      if (changed == scope && !isClosed) _revoke();
    });
  }
  final ScheduleReadRepository repository;
  final ScheduleReadScope scope;
  late final StreamSubscription<ScheduleReadScope> _invalidations;
  static const pageSize = 20, maxVisible = 1000;
  int _epoch = 0;
  Object? _stamp;
  final _requests = <ScheduleKind, int>{};
  final _seenCursors = <ScheduleKind, Set<String>>{};
  String? _appSessionId;
  bool _blockedAppSession = false;
  bool _appViewOpen = false;

  /// Observe the app identity before any route is opened. The first signed-out
  /// state does not consume an injected fixture; losing a bound identity does.
  /// This UI fence never grants access to Core.
  void observeAppSession(String? sessionId) {
    if (isClosed || _blockedAppSession) return;
    if (_appSessionId == null && (sessionId == null || sessionId.isEmpty)) {
      return;
    }
    if (sessionId == null ||
        sessionId.isEmpty ||
        (_appSessionId != null && _appSessionId != sessionId)) {
      _blockedAppSession = true;
      _appViewOpen = false;
      _revoke();
      return;
    }
    if (_appSessionId == null) {
      _appSessionId = sessionId;
      clearVisible();
    }
  }

  bool bindAppSession(String? sessionId) {
    if (isClosed) return false;
    observeAppSession(sessionId);
    if (_blockedAppSession || sessionId == null || sessionId.isEmpty) {
      _blockedAppSession = true;
      _appViewOpen = false;
      _revoke();
      return false;
    }
    _appViewOpen = true;
    return true;
  }

  void _revoke() {
    _epoch++;
    _stamp = null;
    _requests.clear();
    _seenCursors.clear();
    emit(ScheduleReadState(revoked: true));
  }

  Future<void> refresh() async {
    if (isClosed) return;
    if (_blockedAppSession) {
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
    _seenCursors.clear();
    _stamp = stamp;
    emit(ScheduleReadState());
    await Future.wait([
      for (final kind in ScheduleKind.values)
        _load(stamp, kind, null, const []),
    ]);
  }

  Future<void> more(ScheduleKind kind) async {
    final collection = state.collection(kind);
    if (isClosed ||
        state.revoked ||
        collection.stage != ScheduleReadStage.ready ||
        collection.nextCursor == null ||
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

  bool _current(Object stamp, int epoch, ScheduleKind kind, int request) {
    if (isClosed ||
        _epoch != epoch ||
        _requests[kind] != request ||
        _stamp != stamp) {
      return false;
    }
    if (repository.scopeStamp(scope) != stamp) {
      _revoke();
      return false;
    }
    return true;
  }

  void _collection(ScheduleKind kind, ScheduleReadCollection collection) =>
      emit(
        ScheduleReadState(
          collections: {...state.collections, kind: collection},
        ),
      );

  Future<void> _load(
    Object stamp,
    ScheduleKind kind,
    String? cursor,
    List<ScheduleReadItem> prior,
  ) async {
    final epoch = _epoch,
        request = _requests[kind] = (_requests[kind] ?? 0) + 1;
    final limit = (maxVisible - prior.length).clamp(1, pageSize);
    _collection(
      kind,
      ScheduleReadCollection(
        stage: cursor == null
            ? ScheduleReadStage.loading
            : ScheduleReadStage.paging,
        items: prior,
      ),
    );
    try {
      final page = await repository.load(
        scope,
        kind,
        cursor: cursor,
        limit: limit,
      );
      if (!_current(stamp, epoch, kind, request)) return;
      final ids = prior.map((row) => row.id).toSet();
      final cursors = _seenCursors.putIfAbsent(kind, () => <String>{});
      final next = page.nextCursor;
      final previousDue = prior.isEmpty
          ? null
          : (prior.last.start ?? prior.last.trigger);
      final currentDue = page.items.isEmpty
          ? null
          : (page.items.first.start ?? page.items.first.trigger);
      if (previousDue is ScheduleReadInstant &&
          currentDue is ScheduleReadInstant &&
          currentDue.instant.isBefore(previousDue.instant)) {
        throw const ScheduleReadFailure(ScheduleReadFailureKind.malformed);
      }
      if (page.scope != scope ||
          page.kind != kind ||
          page.cursor != cursor ||
          page.limit != limit ||
          page.items.length > limit ||
          (page.nextCursor != null &&
              (page.nextCursor!.isEmpty ||
                  page.nextCursor == cursor ||
                  cursors.contains(page.nextCursor) ||
                  page.items.isEmpty)) ||
          page.items.any(
            (row) =>
                row.scope != scope ||
                row.kind != kind ||
                row.id.isEmpty ||
                row.title.trim().isEmpty ||
                !ids.add(row.id),
          )) {
        throw const ScheduleReadFailure(ScheduleReadFailureKind.malformed);
      }
      if (next != null) cursors.add(next);
      _collection(
        kind,
        ScheduleReadCollection(
          stage: ScheduleReadStage.ready,
          items: [...prior, ...page.items],
          nextCursor: page.nextCursor,
        ),
      );
    } on ScheduleReadFailure catch (failure) {
      if (!_current(stamp, epoch, kind, request)) return;
      if (failure.kind == ScheduleReadFailureKind.revoked ||
          failure.kind == ScheduleReadFailureKind.invalidScope) {
        _revoke();
        return;
      }
      _collection(
        kind,
        ScheduleReadCollection(
          stage: ScheduleReadStage.error,
          failure: failure.kind,
        ),
      );
    } catch (_) {
      if (_current(stamp, epoch, kind, request)) {
        _collection(
          kind,
          ScheduleReadCollection(
            stage: ScheduleReadStage.error,
            failure: ScheduleReadFailureKind.unavailable,
          ),
        );
      }
    }
  }

  /// Forget visible data and invalidate outstanding reads when a route leaves.
  /// A later explicitly opened route must read again under a fresh stamp.
  void clearVisible() {
    if (isClosed) return;
    _epoch++;
    _stamp = null;
    _requests.clear();
    _seenCursors.clear();
    _appViewOpen = false;
    emit(ScheduleReadState(revoked: state.revoked || _blockedAppSession));
  }

  @override
  Future<void> close() async {
    _epoch++;
    await _invalidations.cancel();
    await super.close();
  }
}
