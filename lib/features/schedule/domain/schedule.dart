enum ScheduleKind { reminder, event }

enum ScheduleStatus { active, completed, dismissed }

enum ScheduleRecurrence { none, daily, weekly, monthly }

enum ScheduleGroup { overdue, upcoming, recent }

enum ScheduleDateFilter { all, today, nextSevenDays, past }

/// Local calendar values only, not a notification registration. For reminders
/// startsAt is the intended notification time. For events startsAt and endsAt
/// represent the date/period, optionally associated with a separate reminder.
class ScheduleItem {
  const ScheduleItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.startsAt,
    required this.status,
    required this.recurrence,
    this.endsAt,
    this.notes = '',
    this.linkedEventId,
    this.linkedReminderId,
  });
  final String id;
  final ScheduleKind kind;
  final String title;
  final DateTime startsAt;
  final DateTime? endsAt;
  final ScheduleStatus status;
  final ScheduleRecurrence recurrence;
  final String notes;
  final String? linkedEventId;
  final String? linkedReminderId;
}

class ScheduleDraft {
  const ScheduleDraft({
    required this.kind,
    required this.title,
    required this.startsAt,
    this.endsAt,
    this.eventReminderAt,
    this.notes = '',
    this.recurrence = ScheduleRecurrence.none,
  });
  final ScheduleKind kind;
  final String title;
  final DateTime startsAt;
  final DateTime? endsAt;
  final DateTime? eventReminderAt;
  final String notes;
  final ScheduleRecurrence recurrence;

  bool get valid =>
      title.trim().isNotEmpty &&
      title.trim().length <= 120 &&
      notes.length <= 2000 &&
      !startsAt.isUtc &&
      (endsAt == null || !endsAt!.isUtc) &&
      (eventReminderAt == null || !eventReminderAt!.isUtc) &&
      (kind == ScheduleKind.reminder
          ? endsAt == null && eventReminderAt == null
          : (endsAt == null || !endsAt!.isBefore(startsAt)) &&
                (eventReminderAt == null ||
                    !eventReminderAt!.isAfter(startsAt)));
}

ScheduleGroup scheduleGroup(ScheduleItem item, DateTime now) {
  if (item.status != ScheduleStatus.active) return ScheduleGroup.recent;
  if (item.kind == ScheduleKind.reminder) {
    return item.startsAt.isBefore(now)
        ? ScheduleGroup.overdue
        : ScheduleGroup.upcoming;
  }
  // An elapsed event is past, not an overdue obligation. Ongoing periods
  // remain upcoming/current until their end, without automatic status writes.
  return (item.endsAt ?? item.startsAt).isBefore(now)
      ? ScheduleGroup.recent
      : ScheduleGroup.upcoming;
}

bool scheduleMatchesDate(
  ScheduleItem item,
  ScheduleDateFilter filter,
  DateTime now,
) {
  if (filter == ScheduleDateFilter.all) return true;
  if (filter == ScheduleDateFilter.past) {
    return (item.endsAt ?? item.startsAt).isBefore(now);
  }
  final day = DateTime(now.year, now.month, now.day);
  final until = DateTime(
    day.year,
    day.month,
    day.day + (filter == ScheduleDateFilter.today ? 1 : 7),
  );
  final end = item.endsAt ?? item.startsAt;
  return item.startsAt.isBefore(until) && !end.isBefore(day);
}

/// An explicitly local-only repository. No notification scheduling, Core
/// mutation, calendar permissions, recurrence expansion or external writes.
abstract interface class ScheduleDemoRepository {
  List<ScheduleItem> load();
  ScheduleItem create(ScheduleDraft draft);
  ScheduleItem edit(String id, ScheduleDraft draft);
  ScheduleItem postpone(String id, DateTime when);
  ScheduleItem setStatus(String id, ScheduleStatus status);
}

class ScheduleException implements Exception {
  const ScheduleException();
}
