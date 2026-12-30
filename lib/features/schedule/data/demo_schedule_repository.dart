import '../domain/schedule.dart';

/// Fresh volatile instance per authenticated demo session.
class DemoScheduleRepository implements ScheduleDemoRepository {
  DemoScheduleRepository({DateTime Function()? now, bool russian = false})
    : _now = now ?? DateTime.now {
    final at = _now().toLocal();
    final day = DateTime(at.year, at.month, at.day);
    String t(String en, String ru) => russian ? ru : en;
    final items = [
      ScheduleItem(
        id: 'demo-reminder-overdue',
        kind: ScheduleKind.reminder,
        title: t('Review a sample note', 'Проверить пример заметки'),
        startsAt: at.subtract(const Duration(hours: 2)),
        status: ScheduleStatus.active,
        recurrence: ScheduleRecurrence.none,
      ),
      ScheduleItem(
        id: 'demo-reminder-upcoming',
        kind: ScheduleKind.reminder,
        title: t('Water a demo plant', 'Полить демо-растение'),
        startsAt: at.add(const Duration(hours: 2)),
        status: ScheduleStatus.active,
        recurrence: ScheduleRecurrence.weekly,
      ),
      ScheduleItem(
        id: 'demo-event-upcoming',
        kind: ScheduleKind.event,
        title: t('Sample meeting', 'Пример встречи'),
        startsAt: DateTime(day.year, day.month, day.day + 2, 12),
        endsAt: DateTime(day.year, day.month, day.day + 2, 13),
        linkedReminderId: 'demo-event-reminder',
        status: ScheduleStatus.active,
        recurrence: ScheduleRecurrence.none,
        notes: t(
          'Synthetic event with an optional linked reminder.',
          'Демо-событие с отдельным напоминанием.',
        ),
      ),
      ScheduleItem(
        id: 'demo-event-reminder',
        kind: ScheduleKind.reminder,
        title: t('Sample meeting', 'Пример встречи'),
        startsAt: DateTime(day.year, day.month, day.day + 2, 11, 45),
        linkedEventId: 'demo-event-upcoming',
        status: ScheduleStatus.active,
        recurrence: ScheduleRecurrence.none,
      ),
      ScheduleItem(
        id: 'demo-event-recent',
        kind: ScheduleKind.event,
        title: t('Previous sample event', 'Прошлое демо-событие'),
        startsAt: DateTime(day.year, day.month, day.day - 1, 12),
        status: ScheduleStatus.completed,
        recurrence: ScheduleRecurrence.none,
      ),
    ];
    _items.addEntries(items.map((item) => MapEntry(item.id, item)));
  }

  final DateTime Function() _now;
  final _items = <String, ScheduleItem>{};
  int _next = 0;
  static const maxItems = 100;
  String _id() => 'local-schedule-${++_next}';
  ScheduleItem _require(String id) =>
      _items[id] ?? (throw const ScheduleException());
  @override
  List<ScheduleItem> load() => List.unmodifiable(_items.values);

  @override
  ScheduleItem create(ScheduleDraft draft) {
    final linked = draft.eventReminderAt != null;
    if (!draft.valid || _items.length + (linked ? 2 : 1) > maxItems) {
      throw const ScheduleException();
    }
    final id = _id();
    final reminderId = linked ? _id() : null;
    final item = ScheduleItem(
      id: id,
      kind: draft.kind,
      title: draft.title.trim(),
      startsAt: draft.startsAt,
      endsAt: draft.endsAt,
      status: ScheduleStatus.active,
      recurrence: draft.recurrence,
      notes: draft.notes,
      linkedReminderId: reminderId,
    );
    _items[id] = item;
    if (reminderId != null) {
      _items[reminderId] = _eventReminder(
        item,
        reminderId,
        draft.eventReminderAt!,
      );
    }
    return item;
  }

  @override
  ScheduleItem edit(String id, ScheduleDraft draft) {
    final item = _require(id);
    if (!draft.valid || draft.kind != item.kind) {
      throw const ScheduleException();
    }
    if (item.linkedEventId != null) {
      final event = _require(item.linkedEventId!);
      if (draft.startsAt.isAfter(event.startsAt) ||
          draft.recurrence != ScheduleRecurrence.none) {
        throw const ScheduleException();
      }
    }
    final oldReminderId = item.linkedReminderId;
    final wantsReminder = draft.eventReminderAt != null;
    if (wantsReminder && oldReminderId == null && _items.length >= maxItems) {
      throw const ScheduleException();
    }
    final reminderId = wantsReminder ? (oldReminderId ?? _id()) : null;
    final updated = ScheduleItem(
      id: id,
      kind: item.kind,
      title: draft.title.trim(),
      startsAt: draft.startsAt,
      endsAt: draft.endsAt,
      status: item.status,
      recurrence: draft.recurrence,
      notes: draft.notes,
      linkedEventId: item.linkedEventId,
      linkedReminderId: reminderId,
    );
    // Association changes are atomic in memory and explicit; the independent
    // reminder never inherits a completion/reset from its parent event.
    if (oldReminderId != null && !wantsReminder) _items.remove(oldReminderId);
    if (reminderId != null) {
      final previous = _items[reminderId];
      _items[reminderId] = _eventReminder(
        updated,
        reminderId,
        draft.eventReminderAt!,
        previous: previous,
      );
    }
    _items[id] = updated;
    return updated;
  }

  ScheduleItem _eventReminder(
    ScheduleItem event,
    String id,
    DateTime at, {
    ScheduleItem? previous,
  }) => ScheduleItem(
    id: id,
    kind: ScheduleKind.reminder,
    title: event.title,
    startsAt: at,
    status: previous?.status ?? ScheduleStatus.active,
    recurrence: ScheduleRecurrence.none,
    linkedEventId: event.id,
    notes: previous?.notes ?? '',
  );

  @override
  ScheduleItem postpone(String id, DateTime when) {
    final item = _require(id);
    if (item.kind != ScheduleKind.reminder ||
        item.status != ScheduleStatus.active ||
        when.isUtc ||
        !when.isAfter(item.startsAt) ||
        !when.isAfter(_now().toLocal())) {
      throw const ScheduleException();
    }
    if (item.linkedEventId != null &&
        when.isAfter(_require(item.linkedEventId!).startsAt)) {
      throw const ScheduleException();
    }
    return _save(item, startsAt: when);
  }

  @override
  ScheduleItem setStatus(String id, ScheduleStatus status) {
    final item = _require(id);
    if (item.status == status) return item;
    return _save(item, status: status);
  }

  ScheduleItem _save(
    ScheduleItem item, {
    DateTime? startsAt,
    ScheduleStatus? status,
  }) {
    final updated = ScheduleItem(
      id: item.id,
      kind: item.kind,
      title: item.title,
      startsAt: startsAt ?? item.startsAt,
      endsAt: item.endsAt,
      status: status ?? item.status,
      recurrence: item.recurrence,
      notes: item.notes,
      linkedEventId: item.linkedEventId,
      linkedReminderId: item.linkedReminderId,
    );
    _items[item.id] = updated;
    return updated;
  }
}
