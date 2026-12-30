/// Read-only scope distinct from demo organizer, chat and note membership.
class OrganizerReadScope {
  const OrganizerReadScope.personal() : projectId = null;
  const OrganizerReadScope.project(String this.projectId);
  final String? projectId;
  bool get isPersonal => projectId == null;
  @override
  bool operator ==(Object other) =>
      other is OrganizerReadScope && other.projectId == projectId;
  @override
  int get hashCode => projectId.hashCode;
}

/// Actual storage has goals and tasks on a personal board, not assignees.
enum OrganizerReadKind { goal, task }

enum OrganizerReadStatus {
  todo,
  doing,
  blocked,
  active,
  paused,
  done,
  cancelled,
}

bool validOrganizerStatus(OrganizerReadKind kind, OrganizerReadStatus status) =>
    kind == OrganizerReadKind.goal
    ? const {
        OrganizerReadStatus.active,
        OrganizerReadStatus.paused,
        OrganizerReadStatus.done,
        OrganizerReadStatus.cancelled,
      }.contains(status)
    : const {
        OrganizerReadStatus.todo,
        OrganizerReadStatus.doing,
        OrganizerReadStatus.blocked,
        OrganizerReadStatus.done,
        OrganizerReadStatus.cancelled,
      }.contains(status);

/// Verified counts from a source snapshot, cancelled children excluded.
class OrganizerReadProgress {
  const OrganizerReadProgress({
    required this.todo,
    required this.doing,
    required this.blocked,
    required this.done,
    required this.cancelled,
    required this.total,
    required this.included,
    required this.percent,
  });
  final int todo, doing, blocked, done, cancelled, total, included;
  final double percent;
  bool get valid =>
      [
        todo,
        doing,
        blocked,
        done,
        cancelled,
        total,
        included,
      ].every((n) => n >= 0 && n <= 9007199254740991) &&
      included == todo + doing + blocked + done &&
      total == included + cancelled &&
      percent.isFinite &&
      percent >= 0 &&
      percent <= 100 &&
      (percent - ratio * 100).abs() <= 0.005000001 &&
      (percent * 100 - (percent * 100).round()).abs() < 0.000001;
  double get ratio => included == 0 ? 0 : done / included;
  @override
  bool operator ==(Object other) =>
      other is OrganizerReadProgress &&
      todo == other.todo &&
      doing == other.doing &&
      blocked == other.blocked &&
      done == other.done &&
      cancelled == other.cancelled &&
      total == other.total &&
      included == other.included &&
      percent == other.percent;
  @override
  int get hashCode => Object.hash(
    todo,
    doing,
    blocked,
    done,
    cancelled,
    total,
    included,
    percent,
  );
}

typedef OrganizerReadKey = ({OrganizerReadKind kind, int id});

class OrganizerReadItem {
  const OrganizerReadItem({
    required this.scope,
    required this.id,
    required this.kind,
    required this.ref,
    required this.title,
    required this.status,
    required this.revision,
    required this.createdAt,
    required this.updatedAt,
    required this.progress,
    this.goalId,
    this.dueDate,
    this.criterion,
    this.nextStep,
    this.note,
  });
  final OrganizerReadScope scope;
  final int id, revision;
  final OrganizerReadKind kind;
  final String ref, title;
  final OrganizerReadStatus status;
  final DateTime createdAt, updatedAt;
  final int? goalId;
  final OrganizerReadProgress progress;

  /// Optional exact detail fields and verified legacy date. No assumed priority/assignee.
  final DateTime? dueDate;
  final String? criterion, nextStep, note;
  OrganizerReadKey get key => (kind: kind, id: id);
}

class OrganizerReadPage {
  OrganizerReadPage({
    required this.scope,
    required this.kind,
    required this.cursor,
    required this.limit,
    required this.hasMore,
    required this.nextCursor,
    required List<OrganizerReadItem> items,
  }) : items = List.unmodifiable(items);
  final OrganizerReadScope scope;
  final OrganizerReadKind kind;
  final int? cursor, nextCursor;
  final int limit;
  final bool hasMore;
  final List<OrganizerReadItem> items;
}

class OrganizerReadChild {
  const OrganizerReadChild({
    required this.id,
    required this.ref,
    required this.title,
    required this.status,
    required this.revision,
  });
  final int id, revision;
  final String ref, title;
  final OrganizerReadStatus status;
}

class OrganizerReadChildrenPage {
  OrganizerReadChildrenPage({
    required this.scope,
    required this.parent,
    required this.parentRevision,
    required this.parentState,
    required this.progress,
    required this.cursor,
    required this.nextCursor,
    required this.limit,
    required this.hasMore,
    required List<OrganizerReadChild> items,
  }) : items = List.unmodifiable(items);
  final OrganizerReadScope scope;
  final OrganizerReadKey parent;
  final int parentRevision;
  final OrganizerReadStatus parentState;
  final OrganizerReadProgress progress;
  final int? cursor, nextCursor;
  final int limit;
  final bool hasMore;
  final List<OrganizerReadChild> items;
}

enum OrganizerReadFailureKind {
  unavailable,
  revoked,
  invalidScope,
  malformed,
  notFound,
  stale,
}

class OrganizerReadFailure implements Exception {
  const OrganizerReadFailure(this.kind);
  final OrganizerReadFailureKind kind;
  @override
  String toString() => 'OrganizerReadFailure(${kind.name})';
}

/// An async read-only boundary, with no mutation method or hidden demo fallback.
/// An opaque local scope stamp is invalidated on source authorization changes.
abstract interface class OrganizerReadRepository {
  Object? scopeStamp(OrganizerReadScope scope);
  Stream<OrganizerReadScope> get invalidatedScopes;
  Future<OrganizerReadPage> load(
    OrganizerReadScope scope,
    OrganizerReadKind kind, {
    required int? cursor,
    required int limit,
  });
  Future<OrganizerReadItem> detail(
    OrganizerReadScope scope,
    OrganizerReadKey key,
  );
  Future<OrganizerReadChildrenPage> children(
    OrganizerReadScope scope,
    OrganizerReadKey key, {
    required int? cursor,
    required int limit,
  });
}

class UnavailableOrganizerReadRepository implements OrganizerReadRepository {
  const UnavailableOrganizerReadRepository();
  @override
  Object? scopeStamp(OrganizerReadScope scope) => null;
  @override
  Stream<OrganizerReadScope> get invalidatedScopes => const Stream.empty();
  @override
  Future<OrganizerReadPage> load(
    OrganizerReadScope scope,
    OrganizerReadKind kind, {
    required int? cursor,
    required int limit,
  }) async =>
      throw const OrganizerReadFailure(OrganizerReadFailureKind.unavailable);
  @override
  Future<OrganizerReadItem> detail(
    OrganizerReadScope scope,
    OrganizerReadKey key,
  ) async =>
      throw const OrganizerReadFailure(OrganizerReadFailureKind.unavailable);
  @override
  Future<OrganizerReadChildrenPage> children(
    OrganizerReadScope scope,
    OrganizerReadKey key, {
    required int? cursor,
    required int limit,
  }) async =>
      throw const OrganizerReadFailure(OrganizerReadFailureKind.unavailable);
}
