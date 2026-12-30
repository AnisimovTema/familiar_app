import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/schedule.dart';

sealed class ScheduleEvent {
  const ScheduleEvent();
}

class ScheduleStarted extends ScheduleEvent {
  const ScheduleStarted();
}

class ScheduleRefreshed extends ScheduleEvent {
  const ScheduleRefreshed();
}

class ScheduleKindChanged extends ScheduleEvent {
  const ScheduleKindChanged(this.kind);
  final ScheduleKind? kind;
}

class ScheduleStatusFilterChanged extends ScheduleEvent {
  const ScheduleStatusFilterChanged(this.status);
  final ScheduleStatus? status;
}

class ScheduleDateFilterChanged extends ScheduleEvent {
  const ScheduleDateFilterChanged(this.filter);
  final ScheduleDateFilter filter;
}

class ScheduleGroupToggled extends ScheduleEvent {
  const ScheduleGroupToggled(this.group);
  final ScheduleGroup group;
}

class ScheduleCreated extends ScheduleEvent {
  const ScheduleCreated(this.draft);
  final ScheduleDraft draft;
}

class ScheduleEdited extends ScheduleEvent {
  const ScheduleEdited(this.id, this.draft);
  final String id;
  final ScheduleDraft draft;
}

class SchedulePostponed extends ScheduleEvent {
  const SchedulePostponed(this.id, this.when);
  final String id;
  final DateTime when;
}

class SchedulePostponeHour extends ScheduleEvent {
  const SchedulePostponeHour(this.id);
  final String id;
}

class ScheduleStatusChanged extends ScheduleEvent {
  const ScheduleStatusChanged(this.id, this.status);
  final String id;
  final ScheduleStatus status;
}

class ScheduleState {
  ScheduleState({
    required this.now,
    List<ScheduleItem> items = const [],
    this.kind,
    this.status,
    this.date = ScheduleDateFilter.all,
    Set<ScheduleGroup> collapsed = const {},
    this.failed = false,
  }) : items = List.unmodifiable(items),
       collapsed = Set.unmodifiable(collapsed);
  final DateTime now;
  final List<ScheduleItem> items;
  final ScheduleKind? kind;
  final ScheduleStatus? status;
  final ScheduleDateFilter date;
  final Set<ScheduleGroup> collapsed;
  final bool failed;

  ScheduleItem? find(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  List<ScheduleItem> group(ScheduleGroup group) {
    final matches = items
        .where(
          (item) =>
              scheduleGroup(item, now) == group &&
              (kind == null || item.kind == kind) &&
              (status == null || item.status == status) &&
              scheduleMatchesDate(item, date, now),
        )
        .toList();
    matches.sort((a, b) {
      final time =
          a.startsAt.compareTo(b.startsAt) *
          (group == ScheduleGroup.recent ? -1 : 1);
      return time == 0 ? a.id.compareTo(b.id) : time;
    });
    return matches;
  }

  ScheduleState copyWith({
    DateTime? now,
    List<ScheduleItem>? items,
    ScheduleKind? kind,
    bool clearKind = false,
    ScheduleStatus? status,
    bool clearStatus = false,
    ScheduleDateFilter? date,
    Set<ScheduleGroup>? collapsed,
    bool? failed,
  }) => ScheduleState(
    now: now ?? this.now,
    items: items ?? this.items,
    kind: clearKind ? null : kind ?? this.kind,
    status: clearStatus ? null : status ?? this.status,
    date: date ?? this.date,
    collapsed: collapsed ?? this.collapsed,
    failed: failed ?? this.failed,
  );
}

class ScheduleBloc extends Bloc<ScheduleEvent, ScheduleState> {
  ScheduleBloc(this._repository, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      super(ScheduleState(now: (now ?? DateTime.now)().toLocal())) {
    on<ScheduleEvent>(_handle);
  }
  final ScheduleDemoRepository _repository;
  final DateTime Function() _now;

  void _handle(ScheduleEvent event, Emitter<ScheduleState> emit) {
    try {
      switch (event) {
        case ScheduleStarted() || ScheduleRefreshed():
          break;
        case ScheduleKindChanged(:final kind):
          emit(
            state.copyWith(kind: kind, clearKind: kind == null, failed: false),
          );
          return;
        case ScheduleStatusFilterChanged(:final status):
          emit(
            state.copyWith(
              status: status,
              clearStatus: status == null,
              failed: false,
            ),
          );
          return;
        case ScheduleDateFilterChanged(:final filter):
          emit(state.copyWith(date: filter, failed: false));
          return;
        case ScheduleGroupToggled(:final group):
          final collapsed = {...state.collapsed};
          if (!collapsed.remove(group)) collapsed.add(group);
          emit(state.copyWith(collapsed: collapsed));
          return;
        case ScheduleCreated(:final draft):
          _repository.create(draft);
        case ScheduleEdited(:final id, :final draft):
          _repository.edit(id, draft);
        case SchedulePostponed(:final id, when: final date):
          _repository.postpone(id, date);
        case SchedulePostponeHour(:final id):
          final item = state.find(id);
          if (item == null) throw const ScheduleException();
          final now = _now().toLocal();
          final base = item.startsAt.isAfter(now) ? item.startsAt : now;
          _repository.postpone(id, base.add(const Duration(hours: 1)));
        case ScheduleStatusChanged(:final id, :final status):
          _repository.setStatus(id, status);
      }
      final items = _repository.load();
      final byId = {for (final item in items) item.id: item};
      if (byId.length != items.length ||
          items.any((item) => !_validItem(item, byId))) {
        throw const ScheduleException();
      }
      emit(state.copyWith(items: items, now: _now().toLocal(), failed: false));
    } on ScheduleException {
      emit(state.copyWith(failed: true));
    }
  }

  bool _validItem(ScheduleItem item, Map<String, ScheduleItem> byId) {
    if (item.id.isEmpty ||
        !ScheduleDraft(
          kind: item.kind,
          title: item.title,
          startsAt: item.startsAt,
          endsAt: item.endsAt,
          notes: item.notes,
          recurrence: item.recurrence,
        ).valid) {
      return false;
    }
    final reminderId = item.linkedReminderId;
    final eventId = item.linkedEventId;
    if (reminderId != null) {
      final linked = byId[reminderId];
      if (item.kind != ScheduleKind.event ||
          eventId != null ||
          linked == null ||
          linked.kind != ScheduleKind.reminder ||
          linked.linkedEventId != item.id ||
          linked.startsAt.isAfter(item.startsAt)) {
        return false;
      }
    }
    if (eventId != null) {
      final event = byId[eventId];
      if (item.kind != ScheduleKind.reminder ||
          reminderId != null ||
          item.recurrence != ScheduleRecurrence.none ||
          event == null ||
          event.kind != ScheduleKind.event ||
          event.linkedReminderId != item.id ||
          item.startsAt.isAfter(event.startsAt)) {
        return false;
      }
    }
    return true;
  }
}
