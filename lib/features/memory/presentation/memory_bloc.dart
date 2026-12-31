import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/memory.dart';

sealed class MemoryEvent {
  const MemoryEvent();
}

class MemoryStarted extends MemoryEvent {
  const MemoryStarted();
}

class MemoryMoreRequested extends MemoryEvent {
  const MemoryMoreRequested();
}

class MemoryListToggled extends MemoryEvent {
  const MemoryListToggled();
}

class MemoryDetailRequested extends MemoryEvent {
  const MemoryDetailRequested(this.id);
  final String id;
}

class MemoryConfirmed extends MemoryEvent {
  const MemoryConfirmed(this.id);
  final String id;
}

class MemoryCorrected extends MemoryEvent {
  const MemoryCorrected(this.id, this.correction);
  final String id;
  final MemoryCorrection correction;
}

class MemoryForgotten extends MemoryEvent {
  const MemoryForgotten(this.id, {required this.confirmed});
  final String id;
  final bool confirmed;
}

class MemoryGraphRequested extends MemoryEvent {
  const MemoryGraphRequested();
}

class MemoryNodeSelected extends MemoryEvent {
  const MemoryNodeSelected(this.id);
  final String id;
}

class MemoryCameraChanged extends MemoryEvent {
  const MemoryCameraChanged(this.camera);
  final GraphCamera camera;
}

class MemoryState {
  MemoryState({
    this.summary = const MemorySummary(records: 0, groups: 0, edges: 0),
    List<MemoryRecord> items = const [],
    this.next,
    this.started = false,
    this.expanded = true,
    this.failed = false,
    Map<String, MemoryDetail> details = const {},
    this.graph,
    this.selectedId,
    this.camera = const GraphCamera(),
  }) : items = List.unmodifiable(items),
       details = Map.unmodifiable(details);
  final MemorySummary summary;
  final List<MemoryRecord> items;
  final MemoryCursor? next;
  final bool started, expanded, failed;
  final Map<String, MemoryDetail> details;
  final MemoryGraph? graph;
  final String? selectedId;
  final GraphCamera camera;

  MemoryState copyWith({
    MemorySummary? summary,
    List<MemoryRecord>? items,
    MemoryCursor? next,
    bool clearNext = false,
    bool? started,
    bool? expanded,
    bool? failed,
    Map<String, MemoryDetail>? details,
    MemoryGraph? graph,
    bool clearGraph = false,
    String? selectedId,
    bool clearSelection = false,
    GraphCamera? camera,
  }) => MemoryState(
    summary: summary ?? this.summary,
    items: items ?? this.items,
    next: clearNext ? null : next ?? this.next,
    started: started ?? this.started,
    expanded: expanded ?? this.expanded,
    failed: failed ?? this.failed,
    details: details ?? this.details,
    graph: clearGraph ? null : graph ?? this.graph,
    selectedId: clearSelection ? null : selectedId ?? this.selectedId,
    camera: camera ?? this.camera,
  );
}

class MemoryBloc extends Bloc<MemoryEvent, MemoryState> {
  MemoryBloc(this._repository) : super(MemoryState()) {
    on<MemoryEvent>(_handle);
  }
  static const pageSize = 20;
  final MemoryDemoRepository _repository;

  void _handle(MemoryEvent event, Emitter<MemoryState> emit) {
    try {
      switch (event) {
        case MemoryStarted():
          if (!state.started) _load(emit, initial: true);
          return;
        case MemoryMoreRequested():
          if (!state.started) {
            _load(emit, initial: true);
          } else if (state.next != null) {
            _load(emit, initial: false);
          }
          return;
        case MemoryListToggled():
          emit(state.copyWith(expanded: !state.expanded));
          return;
        case MemoryDetailRequested(:final id):
          emit(
            state.copyWith(
              details: {...state.details, id: _detail(id)},
              failed: false,
            ),
          );
          return;
        case MemoryGraphRequested():
          final summary = _summary();
          final graph = _graph(summary);
          final selected = state.selectedId;
          emit(
            state.copyWith(
              summary: summary,
              graph: graph,
              clearSelection:
                  selected != null &&
                  !graph.nodes.any((node) => node.id == selected),
              failed: false,
            ),
          );
          return;
        case MemoryNodeSelected(:final id):
          if (state.graph?.nodes.any((node) => node.id == id) != true) {
            throw const MemoryException();
          }
          emit(
            state.copyWith(
              selectedId: id,
              details: {...state.details, id: _detail(id)},
              failed: false,
            ),
          );
          return;
        case MemoryCameraChanged(:final camera):
          if (!camera.yaw.isFinite ||
              !camera.pitch.isFinite ||
              !camera.zoom.isFinite ||
              !camera.panX.isFinite ||
              !camera.panY.isFinite) {
            throw const MemoryException();
          }
          emit(
            state.copyWith(
              camera: const GraphCamera()
                  .rotate(camera.yaw, camera.pitch)
                  .withZoom(camera.zoom)
                  .withPan(camera.panX, camera.panY),
            ),
          );
          return;
        case MemoryConfirmed(:final id):
          final updated = _repository.confirm(id);
          _refreshMutation(emit, updated: updated);
          return;
        case MemoryCorrected(:final id, :final correction):
          final updated = _repository.correct(id, correction);
          _refreshMutation(emit, updated: updated);
          return;
        case MemoryForgotten(:final id, :final confirmed):
          if (!confirmed) return;
          _repository.forget(id);
          _refreshMutation(emit, forgotten: id);
          return;
      }
    } on MemoryException {
      emit(state.copyWith(failed: true));
    }
  }

  MemorySummary _summary() {
    final summary = _repository.summary();
    if (summary.records < 0 ||
        summary.records > 60 ||
        summary.groups < 0 ||
        summary.groups > MemoryGroup.values.length ||
        summary.edges < 0 ||
        (summary.records == 0 && (summary.groups != 0 || summary.edges != 0))) {
      throw const MemoryException();
    }
    return summary;
  }

  bool _validRecord(MemoryRecord record) =>
      record.id.isNotEmpty &&
      MemoryCorrection(record.fact, record.tags).valid &&
      !record.addedAt.isUtc &&
      (record.correctedAt == null ||
          !record.correctedAt!.isBefore(record.addedAt)) &&
      (record.origin == MemoryOrigin.active
          ? record.source == MemorySource.explicitDemoRequest &&
                record.originalConfidence == null
          : record.source == MemorySource.demoInference &&
                record.originalConfidence != null &&
                record.originalConfidence!.isFinite &&
                record.originalConfidence! >= 0 &&
                record.originalConfidence! <= 1);

  void _load(Emitter<MemoryState> emit, {required bool initial}) {
    final summary = _summary();
    final cursor = initial ? null : state.next;
    final page = _repository.loadPage(before: cursor, limit: pageSize);
    if (page.items.length > pageSize ||
        page.items.any((record) => !_validRecord(record))) {
      throw const MemoryException();
    }
    final byId = {
      for (final row in initial ? <MemoryRecord>[] : state.items) row.id: row,
    };
    MemoryCursor? previous = cursor;
    for (final record in page.items) {
      final key = MemoryCursor.of(record);
      final existing = byId[record.id];
      if (existing != null) {
        // Tolerate an exact key overlap without duplicating a rendered row.
        if (MemoryCursor.of(existing) != key) throw const MemoryException();
        continue;
      }
      if (previous != null && key.compareTo(previous) <= 0) {
        throw const MemoryException();
      }
      byId[record.id] = record;
      previous = key;
    }
    final next = page.next;
    if (next != null &&
        (page.items.length != pageSize ||
            page.items.isEmpty ||
            next != MemoryCursor.of(page.items.last) ||
            previous != next ||
            (cursor != null && next.compareTo(cursor) <= 0))) {
      throw const MemoryException();
    }
    if (byId.length > summary.records ||
        (next == null && byId.length != summary.records)) {
      throw const MemoryException();
    }
    emit(
      state.copyWith(
        items: byId.values.toList(),
        summary: summary,
        next: next,
        clearNext: next == null,
        started: true,
        failed: false,
      ),
    );
  }

  MemoryDetail _detail(String id) {
    final detail = _repository.detail(id);
    if (detail.record.id != id ||
        !_validRecord(detail.record) ||
        detail.related.any(
          (related) => related.record.id == id || !_validRecord(related.record),
        ) ||
        detail.related.map((related) => related.record.id).toSet().length !=
            detail.related.length) {
      throw const MemoryException();
    }
    return detail;
  }

  MemoryGraph _graph(MemorySummary summary) {
    final graph = _repository.graph();
    final ids = graph.nodes.map((node) => node.id).toSet();
    if (graph.nodes.length != summary.records ||
        graph.nodes.length > 60 ||
        graph.edges.length != summary.edges ||
        graph.groups != summary.groups ||
        ids.length != graph.nodes.length ||
        graph.nodes.any(
          (node) =>
              node.id.isEmpty ||
              node.label.trim().isEmpty ||
              [
                node.position.x,
                node.position.y,
                node.position.z,
              ].any((value) => !value.isFinite || value.abs() > 1),
        )) {
      throw const MemoryException();
    }
    final pairs = <String>{};
    for (final edge in graph.edges) {
      final pair = [edge.from, edge.to]..sort();
      if (edge.from == edge.to ||
          !ids.contains(edge.from) ||
          !ids.contains(edge.to) ||
          !pairs.add(pair.join('|'))) {
        throw const MemoryException();
      }
    }
    return graph;
  }

  void _refreshMutation(
    Emitter<MemoryState> emit, {
    MemoryRecord? updated,
    String? forgotten,
  }) {
    if (updated != null && !_validRecord(updated)) {
      throw const MemoryException();
    }
    final items = [
      for (final item in state.items)
        if (item.id != forgotten) updated?.id == item.id ? updated! : item,
    ];
    final summary = _summary();
    final details = <String, MemoryDetail>{};
    for (final id in state.details.keys) {
      if (id != forgotten) details[id] = _detail(id);
    }
    final graph = state.graph == null ? null : _graph(summary);
    emit(
      state.copyWith(
        items: items,
        summary: summary,
        details: details,
        graph: graph,
        clearSelection: state.selectedId == forgotten,
        failed: false,
      ),
    );
  }
}
