import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/organizer.dart';

sealed class OrganizerEvent {
  const OrganizerEvent();
}

class OrganizerStarted extends OrganizerEvent {
  const OrganizerStarted();
}

class OrganizerFilterChanged extends OrganizerEvent {
  const OrganizerFilterChanged(this.status);
  final OrganizerStatus? status;
}

class OrganizerGroupToggled extends OrganizerEvent {
  const OrganizerGroupToggled(this.kind);
  final OrganizerKind kind;
}

class OrganizerStepsToggled extends OrganizerEvent {
  const OrganizerStepsToggled(this.id);
  final String id;
}

class OrganizerCreated extends OrganizerEvent {
  const OrganizerCreated(this.draft);
  final OrganizerDraft draft;
}

class OrganizerEdited extends OrganizerEvent {
  const OrganizerEdited(this.id, this.draft);
  final String id;
  final OrganizerDraft draft;
}

class OrganizerStatusChanged extends OrganizerEvent {
  const OrganizerStatusChanged(this.id, this.status);
  final String id;
  final OrganizerStatus status;
}

class OrganizerStepChanged extends OrganizerEvent {
  const OrganizerStepChanged(this.id, this.stepId, this.done);
  final String id;
  final String stepId;
  final bool done;
}

class OrganizerState {
  OrganizerState({
    List<OrganizerItem> items = const [],
    Set<OrganizerKind> collapsed = const {},
    Set<String> expandedSteps = const {},
    this.filter,
    this.failed = false,
  }) : items = List.unmodifiable(items),
       collapsed = Set.unmodifiable(collapsed),
       expandedSteps = Set.unmodifiable(expandedSteps);
  final List<OrganizerItem> items;
  final Set<OrganizerKind> collapsed;
  final Set<String> expandedSteps;
  final OrganizerStatus? filter;
  final bool failed;

  OrganizerItem? find(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  List<OrganizerItem> forKind(OrganizerKind kind) {
    final result = items
        .where(
          (item) =>
              item.kind == kind && (filter == null || item.status == filter),
        )
        .toList();
    result.sort((a, b) {
      final status = (a.status == OrganizerStatus.done ? 1 : 0).compareTo(
        b.status == OrganizerStatus.done ? 1 : 0,
      );
      if (status != 0) return status;
      final priority = b.priority.index.compareTo(a.priority.index);
      if (priority != 0) return priority;
      if (a.due != null && b.due != null) {
        final due = a.due!.compareTo(b.due!);
        if (due != 0) return due;
      } else if (a.due != null || b.due != null) {
        return a.due == null ? 1 : -1;
      }
      return a.id.compareTo(b.id);
    });
    return result;
  }

  OrganizerState copyWith({
    List<OrganizerItem>? items,
    Set<OrganizerKind>? collapsed,
    Set<String>? expandedSteps,
    OrganizerStatus? filter,
    bool clearFilter = false,
    bool? failed,
  }) => OrganizerState(
    items: items ?? this.items,
    collapsed: collapsed ?? this.collapsed,
    expandedSteps: expandedSteps ?? this.expandedSteps,
    filter: clearFilter ? null : filter ?? this.filter,
    failed: failed ?? this.failed,
  );
}

class OrganizerBloc extends Bloc<OrganizerEvent, OrganizerState> {
  OrganizerBloc(this._repository) : super(OrganizerState()) {
    on<OrganizerEvent>(_handle);
  }
  final OrganizerDemoRepository _repository;

  void _handle(OrganizerEvent event, Emitter<OrganizerState> emit) {
    try {
      switch (event) {
        case OrganizerStarted():
          break;
        case OrganizerFilterChanged(:final status):
          emit(
            state.copyWith(
              filter: status,
              clearFilter: status == null,
              failed: false,
            ),
          );
          return;
        case OrganizerGroupToggled(:final kind):
          final collapsed = {...state.collapsed};
          if (!collapsed.remove(kind)) collapsed.add(kind);
          emit(state.copyWith(collapsed: collapsed));
          return;
        case OrganizerStepsToggled(:final id):
          if (state.find(id) == null) return;
          final expanded = {...state.expandedSteps};
          if (!expanded.remove(id)) expanded.add(id);
          emit(state.copyWith(expandedSteps: expanded));
          return;
        case OrganizerCreated(:final draft):
          _repository.create(draft);
        case OrganizerEdited(:final id, :final draft):
          _repository.edit(id, draft);
        case OrganizerStatusChanged(:final id, :final status):
          _repository.setStatus(id, status);
        case OrganizerStepChanged(:final id, :final stepId, :final done):
          _repository.setStepDone(id, stepId, done);
      }
      final items = _repository.load();
      if (items.map((item) => item.id).toSet().length != items.length) {
        throw const OrganizerException();
      }
      emit(state.copyWith(items: items, failed: false));
    } on OrganizerException {
      emit(state.copyWith(failed: true));
    }
  }
}
