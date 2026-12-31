import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/plugin_catalog.dart';

sealed class PluginCatalogEvent {
  const PluginCatalogEvent();
}

class PluginCatalogOpened extends PluginCatalogEvent {
  const PluginCatalogOpened();
}

class PluginCatalogMoreRequested extends PluginCatalogEvent {
  const PluginCatalogMoreRequested();
}

class PluginCatalogState {
  const PluginCatalogState({
    this.items = const [],
    this.nextAfter,
    this.loading = false,
    this.loaded = false,
    this.failure,
  });
  final List<PluginSummary> items;
  final int? nextAfter;
  final bool loading, loaded;
  final PluginCatalogFailureKind? failure;
}

/// Read-only state. It never contains draft files or a local authorization
/// proof. A failed page clears prior state rather than mixing stale revisions.
class PluginCatalogBloc extends Bloc<PluginCatalogEvent, PluginCatalogState> {
  PluginCatalogBloc(this.repository, {this.pageSize = 20})
    : super(const PluginCatalogState()) {
    on<PluginCatalogOpened>((event, emit) => _load(emit, reset: true));
    on<PluginCatalogMoreRequested>((event, emit) => _load(emit, reset: false));
  }
  final PluginCatalogRepository repository;
  final int pageSize;
  bool _closing = false;
  @override
  Future<void> close() {
    _closing = true;
    return super.close();
  }

  Future<void> _load(
    Emitter<PluginCatalogState> emit, {
    required bool reset,
  }) async {
    if (_closing || state.loading || (!reset && state.nextAfter == null)) {
      return;
    }
    final previous = reset ? <PluginSummary>[] : state.items;
    final after = reset ? 0 : state.nextAfter!;
    emit(
      PluginCatalogState(
        items: previous,
        loading: true,
        loaded: !reset,
        nextAfter: reset ? null : after,
      ),
    );
    try {
      final page = await repository.page(after: after, limit: pageSize);
      if (_closing || isClosed || emit.isDone) return;
      // Even an injected repository must not reintroduce duplicate or foreign
      // versions, backwards cursors or more rows than were explicitly sought.
      final seen = previous.map((v) => v.ref).toSet();
      var last = after;
      if (page.items.length > pageSize ||
          previous.length + page.items.length > 1000) {
        throw const PluginCatalogFailure(PluginCatalogFailureKind.malformed);
      }
      for (final item in page.items) {
        if (item.rowId <= last || !seen.add(item.ref) || item.executable) {
          throw const PluginCatalogFailure(PluginCatalogFailureKind.mismatch);
        }
        last = item.rowId;
      }
      if (page.nextAfter != null &&
          (page.items.length != pageSize || page.nextAfter != last)) {
        throw const PluginCatalogFailure(PluginCatalogFailureKind.malformed);
      }
      emit(
        PluginCatalogState(
          items: List.unmodifiable([...previous, ...page.items]),
          nextAfter: page.nextAfter,
          loaded: true,
        ),
      );
    } on PluginCatalogFailure catch (e) {
      if (!_closing && !isClosed && !emit.isDone) {
        emit(PluginCatalogState(loaded: true, failure: e.kind));
      }
    } catch (_) {
      if (!_closing && !isClosed && !emit.isDone) {
        emit(
          const PluginCatalogState(
            loaded: true,
            failure: PluginCatalogFailureKind.unavailable,
          ),
        );
      }
    }
  }
}

class PluginDetailRequested {
  const PluginDetailRequested();
}

class PluginDetailState {
  const PluginDetailState({this.detail, this.loading = false, this.failure});
  final PluginDetail? detail;
  final bool loading;
  final PluginCatalogFailureKind? failure;
}

class PluginDetailBloc extends Bloc<PluginDetailRequested, PluginDetailState> {
  PluginDetailBloc(this.repository, this.expected)
    : super(const PluginDetailState()) {
    on<PluginDetailRequested>((event, emit) async {
      if (_closing || state.loading) return;
      emit(const PluginDetailState(loading: true));
      try {
        final detail = await repository.detail(expected);
        if (_closing || isClosed || emit.isDone) return;
        if (detail == null) {
          throw const PluginCatalogFailure(PluginCatalogFailureKind.missing);
        }
        if (!detail.summary.matches(expected) || detail.summary.executable) {
          throw const PluginCatalogFailure(PluginCatalogFailureKind.mismatch);
        }
        emit(PluginDetailState(detail: detail));
      } on PluginCatalogFailure catch (e) {
        if (!_closing && !isClosed && !emit.isDone) {
          emit(PluginDetailState(failure: e.kind));
        }
      } catch (_) {
        if (!_closing && !isClosed && !emit.isDone) {
          emit(
            const PluginDetailState(
              failure: PluginCatalogFailureKind.unavailable,
            ),
          );
        }
      }
    });
  }
  final PluginCatalogRepository repository;
  final PluginSummary expected;
  bool _closing = false;
  @override
  Future<void> close() {
    _closing = true;
    return super.close();
  }
}
