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

/// Stored kind is independent of explicitly verified ownership.
enum OrganizerReadKind { goal, task }

/// Unknown means no explicit stored ownership. Never infer it from titles,
/// actors, tasks in a goal, or synthetic demo data.
enum OrganizerReadOwner { user, assistant, unknown }

enum OrganizerOwnershipProvenance { legacyUnclassified, ownerAdopted }

/// Separate metadata revision/provenance, independent of business record
/// revision. Null metadata is only permitted for legacy v0.11 transport.
class OrganizerReadOwnership {
  const OrganizerReadOwnership({
    required this.scope,
    required this.assignee,
    required this.metadataRevision,
    required this.provenance,
    this.classifiedBy,
    this.classifiedAt,
    this.sourceRecordRevision,
  });
  final OrganizerReadScope scope;
  final OrganizerReadOwner assignee;
  final int metadataRevision;
  final OrganizerOwnershipProvenance provenance;
  final String? classifiedBy;
  final DateTime? classifiedAt;
  final int? sourceRecordRevision;
  bool validFor(OrganizerReadScope expectedScope, int recordRevision) =>
      scope == expectedScope &&
      (assignee == OrganizerReadOwner.unknown
          ? metadataRevision == 0 &&
                provenance == OrganizerOwnershipProvenance.legacyUnclassified &&
                classifiedBy == null &&
                classifiedAt == null &&
                sourceRecordRevision == null
          : metadataRevision > 0 &&
                provenance == OrganizerOwnershipProvenance.ownerAdopted &&
                classifiedBy == 'owner-local' &&
                classifiedAt != null &&
                classifiedAt!.isUtc &&
                sourceRecordRevision != null &&
                sourceRecordRevision! > 0 &&
                sourceRecordRevision! <= recordRevision);
  @override
  bool operator ==(Object other) =>
      other is OrganizerReadOwnership &&
      scope == other.scope &&
      assignee == other.assignee &&
      metadataRevision == other.metadataRevision &&
      provenance == other.provenance &&
      classifiedBy == other.classifiedBy &&
      classifiedAt == other.classifiedAt &&
      sourceRecordRevision == other.sourceRecordRevision;
  @override
  int get hashCode => Object.hash(
    scope,
    assignee,
    metadataRevision,
    provenance,
    classifiedBy,
    classifiedAt,
    sourceRecordRevision,
  );
}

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
    this.ownership,
    this.dueDate,
    this.criterion,
    this.nextStep,
    this.note,
  });
  final OrganizerReadScope scope;
  final int id, revision;
  final OrganizerReadKind kind;
  final OrganizerReadOwnership? ownership;
  OrganizerReadOwner get owner =>
      ownership?.assignee ?? OrganizerReadOwner.unknown;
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
    this.ownerFilter,
    required this.cursor,
    required this.limit,
    required this.hasMore,
    required this.nextCursor,
    required List<OrganizerReadItem> items,
  }) : items = List.unmodifiable(items);
  final OrganizerReadScope scope;
  final OrganizerReadKind kind;
  final OrganizerReadOwner? ownerFilter;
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
    this.ownership,
  });
  final int id, revision;
  final String ref, title;
  final OrganizerReadStatus status;
  final OrganizerReadOwnership? ownership;
  OrganizerReadOwner get owner =>
      ownership?.assignee ?? OrganizerReadOwner.unknown;
}

class OrganizerReadChildrenPage {
  OrganizerReadChildrenPage({
    required this.scope,
    required this.parent,
    required this.parentRevision,
    required this.parentState,
    this.parentOwnership,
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
  final OrganizerReadOwnership? parentOwnership;
  OrganizerReadOwner get parentOwner =>
      parentOwnership?.assignee ?? OrganizerReadOwner.unknown;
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
  bool get ownershipAvailable;
  Object? scopeStamp(OrganizerReadScope scope);
  Stream<OrganizerReadScope> get invalidatedScopes;
  Future<OrganizerReadPage> load(
    OrganizerReadScope scope,
    OrganizerReadKind kind, {
    OrganizerReadOwner? ownerFilter,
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
  bool get ownershipAvailable => false;
  @override
  Object? scopeStamp(OrganizerReadScope scope) => null;
  @override
  Stream<OrganizerReadScope> get invalidatedScopes => const Stream.empty();
  @override
  Future<OrganizerReadPage> load(
    OrganizerReadScope scope,
    OrganizerReadKind kind, {
    OrganizerReadOwner? ownerFilter,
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
