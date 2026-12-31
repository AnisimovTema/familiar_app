import 'schedule.dart';

/// These fields describe verified source facts, not local notification jobs.
/// Date-only values deliberately have no timezone or manufactured midnight.
sealed class ScheduleReadTime {
  const ScheduleReadTime();
}

class ScheduleReadDate extends ScheduleReadTime {
  const ScheduleReadDate(this.isoDate);
  final String isoDate;
}

class ScheduleReadInstant extends ScheduleReadTime {
  const ScheduleReadInstant({
    required this.instant,
    required this.sourceText,
    this.zone,
  });
  final DateTime instant;
  final String sourceText;
  final String? zone;
}

/// Explicit distinction between a calendar date, period, and reminder trigger.
/// No automatic conversion from a deadline or event date to a trigger.
enum ScheduleReadStatus { pending, delivered, cancelled, planned }

enum ScheduleReminderState { pending, delivered, cancelled, none, unknown }

enum ScheduleReadOrigin { ownerTurn, ownerProposal }

class ScheduleReadItem {
  const ScheduleReadItem({
    required this.scope,
    required this.kind,
    required this.id,
    required this.title,
    this.start,
    this.end,
    this.trigger,
    this.deadline,
    this.status,
    this.reminderState,
    this.origin,
    this.recurrence,
    this.notes,
  });
  final ScheduleReadScope scope;
  final ScheduleKind kind;
  final String id, title;
  final ScheduleReadTime? start, end, trigger, deadline;
  final ScheduleReadStatus? status;
  final ScheduleReminderState? reminderState;
  final ScheduleReadOrigin? origin;
  final String? recurrence, notes;
}

/// Scope identity is not inferred from a title, creator or current UI route.
class ScheduleReadScope {
  const ScheduleReadScope.personal() : projectId = null;
  const ScheduleReadScope.project(int this.projectId);
  final int? projectId;
  @override
  bool operator ==(Object other) =>
      other is ScheduleReadScope && other.projectId == projectId;
  @override
  int get hashCode => projectId.hashCode;
}

class ScheduleReadPage {
  ScheduleReadPage({
    required this.scope,
    required this.kind,
    required this.cursor,
    required this.limit,
    required List<ScheduleReadItem> items,
    this.nextCursor,
  }) : items = List.unmodifiable(items);
  final ScheduleReadScope scope;
  final ScheduleKind kind;
  final String? cursor, nextCursor;
  final int limit;
  final List<ScheduleReadItem> items;
}

enum ScheduleReadFailureKind {
  revoked,
  invalidScope,
  malformed,
  unavailable,
  notFound,
  network,
  timeout,
  rateLimited,
}

class ScheduleReadFailure implements Exception {
  const ScheduleReadFailure(this.kind);
  final ScheduleReadFailureKind kind;
}

/// Read-only, asynchronous fixture boundary. It has no create, edit, dismiss,
/// register notification, calendar-provider or system permission operation.
abstract interface class ScheduleReadRepository {
  Object? scopeStamp(ScheduleReadScope scope);
  Stream<ScheduleReadScope> get invalidatedScopes;
  Future<ScheduleReadPage> load(
    ScheduleReadScope scope,
    ScheduleKind kind, {
    String? cursor,
    required int limit,
  });
}
