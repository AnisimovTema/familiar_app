/// v0.16 project organizer is not the legacy personal board. Record IDs are
/// canonical 32-hex, project IDs are explicit numeric Core identities.
class ProjectOrganizerScope {
  const ProjectOrganizerScope(this.projectId);
  final int projectId;
  bool get valid => projectId > 0;
  @override
  bool operator ==(Object other) =>
      other is ProjectOrganizerScope && other.projectId == projectId;
  @override
  int get hashCode => projectId.hashCode;
}

enum ProjectOrganizerKind { goal, task, subtask }

enum ProjectOrganizerAssignee { user, assistant }

enum ProjectOrganizerStatus {
  active,
  paused,
  todo,
  doing,
  blocked,
  done,
  cancelled,
}

typedef ProjectOrganizerKey = ({ProjectOrganizerKind kind, String id});

bool validProjectRecordId(String value) =>
    value.length == 32 && RegExp(r'^[0-9a-f]{32}$').hasMatch(value);
bool validProjectStatus(
  ProjectOrganizerKind kind,
  ProjectOrganizerStatus status,
) => switch (kind) {
  ProjectOrganizerKind.goal => const {
    ProjectOrganizerStatus.active,
    ProjectOrganizerStatus.paused,
    ProjectOrganizerStatus.done,
    ProjectOrganizerStatus.cancelled,
  }.contains(status),
  ProjectOrganizerKind.task || ProjectOrganizerKind.subtask => const {
    ProjectOrganizerStatus.todo,
    ProjectOrganizerStatus.doing,
    ProjectOrganizerStatus.blocked,
    ProjectOrganizerStatus.done,
    ProjectOrganizerStatus.cancelled,
  }.contains(status),
};
String projectOrganizerRef(ProjectOrganizerKind kind, String id) =>
    '${switch (kind) {
      ProjectOrganizerKind.goal => 'PG',
      ProjectOrganizerKind.task => 'PT',
      ProjectOrganizerKind.subtask => 'PS',
    }}$id';

class ProjectOrganizerProgress {
  const ProjectOrganizerProgress({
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
  bool get valid {
    final counts = [todo, doing, blocked, done, cancelled];
    if (counts.any((n) => n < 0) ||
        total < 0 ||
        included < 0 ||
        !percent.isFinite ||
        percent < 0 ||
        percent > 100) {
      return false;
    }
    final sum = counts.fold(BigInt.zero, (value, n) => value + BigInt.from(n));
    if (sum != BigInt.from(total) || included != total - cancelled) {
      return false;
    }
    final exact = included == 0 ? 0.0 : 100 * (done.toDouble() / included);
    // Python round(...,2) on a double; permit only that precision/tie tolerance.
    return (percent - exact).abs() <= 0.005000001 &&
        (percent * 100 - (percent * 100).round()).abs() < 0.000001;
  }

  double get ratio => percent / 100;
  @override
  bool operator ==(Object other) =>
      other is ProjectOrganizerProgress &&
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

/// Subtasks have inherited assignee and parent revision, not an independent
/// assignee or progress. Goal/task progress is a read snapshot, not immutable
/// under the parent's business revision.
class ProjectOrganizerRecord {
  const ProjectOrganizerRecord({
    required this.scope,
    required this.kind,
    required this.id,
    required this.ref,
    required this.title,
    required this.status,
    required this.revision,
    required this.creator,
    required this.createdAt,
    required this.updatedAt,
    this.assignee,
    this.progress,
    this.goalId,
    this.taskId,
    this.inheritedAssignee,
    this.parentRevision,
  });
  final ProjectOrganizerScope scope;
  final ProjectOrganizerKind kind;
  final String id, ref, title, creator;
  final ProjectOrganizerStatus status;
  final int revision;
  final DateTime createdAt, updatedAt;
  final ProjectOrganizerAssignee? assignee, inheritedAssignee;
  final ProjectOrganizerProgress? progress;
  final String? goalId, taskId;
  final int? parentRevision;
  ProjectOrganizerKey get key => (kind: kind, id: id);
  bool get valid {
    if (!scope.valid ||
        !validProjectRecordId(id) ||
        ref != projectOrganizerRef(kind, id) ||
        title.trim().isEmpty ||
        title.runes.length > 300 ||
        title.runes.any((r) => r < 32 || (r >= 0xd800 && r <= 0xdfff)) ||
        creator != 'owner-local' ||
        revision < 1 ||
        !createdAt.isUtc ||
        !updatedAt.isUtc ||
        updatedAt.isBefore(createdAt) ||
        !validProjectStatus(kind, status)) {
      return false;
    }
    if (kind == ProjectOrganizerKind.subtask) {
      return assignee == null &&
          progress == null &&
          goalId == null &&
          taskId != null &&
          validProjectRecordId(taskId!) &&
          inheritedAssignee != null &&
          parentRevision != null &&
          parentRevision! > 0;
    }
    return assignee != null &&
        progress?.valid == true &&
        taskId == null &&
        inheritedAssignee == null &&
        parentRevision == null &&
        (kind == ProjectOrganizerKind.goal
            ? goalId == null
            : goalId == null || validProjectRecordId(goalId!));
  }

  bool sameBusinessRecord(ProjectOrganizerRecord other) =>
      scope == other.scope &&
      key == other.key &&
      ref == other.ref &&
      revision == other.revision &&
      title == other.title &&
      status == other.status &&
      creator == other.creator &&
      createdAt == other.createdAt &&
      updatedAt == other.updatedAt &&
      assignee == other.assignee &&
      goalId == other.goalId &&
      taskId == other.taskId &&
      inheritedAssignee == other.inheritedAssignee &&
      parentRevision == other.parentRevision;
}

class ProjectOrganizerPage {
  ProjectOrganizerPage({
    required this.scope,
    required this.kind,
    required this.limit,
    required List<ProjectOrganizerRecord> items,
    required this.cursor,
    required this.nextCursor,
    this.parentId,
    this.assignee,
    this.status,
  }) : items = List.unmodifiable(items);
  final ProjectOrganizerScope scope;
  final ProjectOrganizerKind kind;
  final int limit;
  final List<ProjectOrganizerRecord> items;
  final String? cursor, nextCursor, parentId;
  final ProjectOrganizerAssignee? assignee;
  final ProjectOrganizerStatus? status;
  bool get hasMore => nextCursor != null;
}

enum ProjectOrganizerFailureKind {
  revoked,
  invalidScope,
  malformed,
  notFound,
  stale,
  unavailable,
  network,
  timeout,
  rateLimited,
}

class ProjectOrganizerFailure implements Exception {
  const ProjectOrganizerFailure(this.kind);
  final ProjectOrganizerFailureKind kind;
}

/// Read-only exact-project repository. No grants, writes, discovery, legacy
/// personal fallback, owner proof, action execution or arbitrary path.
abstract interface class ProjectOrganizerReadRepository {
  Object? scopeStamp(ProjectOrganizerScope scope);
  Stream<ProjectOrganizerScope> get invalidatedScopes;
  Future<ProjectOrganizerPage> load(
    ProjectOrganizerScope scope,
    ProjectOrganizerKind kind, {
    String? parentId,
    String? cursor,
    required int limit,
    ProjectOrganizerAssignee? assignee,
    ProjectOrganizerStatus? status,
  });
  Future<ProjectOrganizerRecord> detail(
    ProjectOrganizerScope scope,
    ProjectOrganizerKey key, {
    String? parentId,
  });
}
