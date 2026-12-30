import 'dart:async';
import '../../mobile_pairing/domain/mobile_pairing.dart';
import '../domain/project_organizer_read.dart';

/// Bootstrap describes a fixed fixture target, NOT an issued grant. Actual
/// Core authorizes every read; grant is asserted only by the isolated driver.
class ProjectOrganizerFixtureTarget {
  ProjectOrganizerFixtureTarget.fromFixtureMetadata(Map<String, dynamic> data)
    : scope = ProjectOrganizerScope(_projectId(data['project_id'])) {
    if (data.length != 5 ||
        data['capability'] != 'project.organizer.read' ||
        data['read'] != true ||
        data['write'] != false ||
        data['grant_after_exchange'] != true) {
      throw const ProjectOrganizerFailure(
        ProjectOrganizerFailureKind.invalidScope,
      );
    }
  }
  final ProjectOrganizerScope scope;
}

/// Closed GET vocabulary, exact parent IDs, no raw URL/method/body/bearer.
class ProjectOrganizerFixtureCall {
  ProjectOrganizerFixtureCall({
    required this.scope,
    required this.kind,
    this.id,
    this.parentId,
    this.cursor,
    this.limit = 20,
    this.assignee,
    this.status,
  }) {
    if (!scope.valid) {
      throw const ProjectOrganizerFailure(
        ProjectOrganizerFailureKind.invalidScope,
      );
    }
    if (limit < 1 ||
        limit > 100 ||
        (id != null && !validProjectRecordId(id!)) ||
        (parentId != null && !validProjectRecordId(parentId!)) ||
        (cursor != null && !validProjectRecordId(cursor!)) ||
        (status != null && !validProjectStatus(kind, status!)) ||
        kind == ProjectOrganizerKind.goal && parentId != null ||
        kind == ProjectOrganizerKind.subtask &&
            (parentId == null || assignee != null) ||
        kind == ProjectOrganizerKind.task && parentId != null && id != null ||
        id != null && (cursor != null || assignee != null || status != null)) {
      _malformed();
    }
  }
  final ProjectOrganizerScope scope;
  final ProjectOrganizerKind kind;
  final String? id, parentId, cursor;
  final int limit;
  final ProjectOrganizerAssignee? assignee;
  final ProjectOrganizerStatus? status;
  bool get rootList => id == null && parentId == null;
  List<String> get path => [
    'project-organizer',
    'projects',
    '${scope.projectId}',
    ...switch (kind) {
      ProjectOrganizerKind.goal => ['goals', ?id],
      ProjectOrganizerKind.task => [
        if (parentId != null) ...['goals', parentId!],
        'tasks',
        ?id,
      ],
      ProjectOrganizerKind.subtask => ['tasks', parentId!, 'subtasks', ?id],
    },
  ];
  Map<String, String>? get params => id != null
      ? null
      : {
          'limit': '$limit',
          'state': status?.name ?? 'all',
          if (kind != ProjectOrganizerKind.subtask)
            'assignee': assignee?.name ?? 'all',
          'cursor': ?cursor,
        };
}

typedef ProjectOrganizerFixtureWire =
    Future<Map<String, dynamic>> Function(ProjectOrganizerFixtureCall call);

class MobileProjectOrganizerFixtureRepository
    implements ProjectOrganizerReadRepository {
  MobileProjectOrganizerFixtureRepository({
    required ProjectOrganizerFixtureTarget target,
    required ProjectOrganizerFixtureWire wire,
    required bool Function() sessionCurrent,
    required Stream<void> sessionInvalidations,
  }) : _scope = target.scope,
       _wire = wire,
       _sessionCurrent = sessionCurrent {
    _sessionChanges = sessionInvalidations.listen((_) {
      if (!_sessionCurrent()) _clear();
    });
  }
  final ProjectOrganizerScope _scope;
  final ProjectOrganizerFixtureWire _wire;
  final bool Function() _sessionCurrent;
  final _invalidations = StreamController<ProjectOrganizerScope>.broadcast(
    sync: true,
  );
  late final StreamSubscription<void> _sessionChanges;
  Object? _stamp = Object();
  bool _closed = false;
  @override
  Object? scopeStamp(ProjectOrganizerScope scope) {
    if (_closed || !_sessionCurrent()) {
      if (!_closed) _clear();
      return null;
    }
    return scope == _scope ? _stamp : null;
  }

  @override
  Stream<ProjectOrganizerScope> get invalidatedScopes => _invalidations.stream;
  void _clear() {
    if (_stamp != null) {
      _stamp = null;
      if (!_closed) _invalidations.add(_scope);
    }
  }

  Future<void> dispose() async {
    if (_closed) return;
    _clear();
    _closed = true;
    await _sessionChanges.cancel();
    await _invalidations.close();
  }

  Object _require(ProjectOrganizerScope scope) {
    final stamp = scopeStamp(scope);
    if (stamp == null) {
      throw const ProjectOrganizerFailure(
        ProjectOrganizerFailureKind.invalidScope,
      );
    }
    return stamp;
  }

  void _still(ProjectOrganizerScope scope, Object stamp) {
    if (scopeStamp(scope) != stamp) {
      throw const ProjectOrganizerFailure(ProjectOrganizerFailureKind.revoked);
    }
  }

  Future<Map<String, dynamic>> _call(
    ProjectOrganizerFixtureCall call,
    Object stamp,
  ) async {
    _still(call.scope, stamp);
    try {
      final result = await _wire(call);
      _still(call.scope, stamp);
      return result;
    } on PairingFailure catch (error) {
      _still(call.scope, stamp);
      switch (error.kind) {
        case PairingFailureKind.unauthorized:
        case PairingFailureKind.forbidden:
          _clear();
          throw const ProjectOrganizerFailure(
            ProjectOrganizerFailureKind.revoked,
          );
        case PairingFailureKind.notFound:
          if (call.rootList) {
            _clear();
            throw const ProjectOrganizerFailure(
              ProjectOrganizerFailureKind.revoked,
            );
          }
          // Detail/children 404 is deliberately ambiguous. Check one exact
          // root collection to distinguish missing record from lost grant.
          final root = call.kind == ProjectOrganizerKind.subtask
              ? ProjectOrganizerKind.task
              : call.kind;
          final check = ProjectOrganizerFixtureCall(
            scope: call.scope,
            kind: root,
            limit: 1,
          );
          _page(await _call(check, stamp), check);
          throw const ProjectOrganizerFailure(
            ProjectOrganizerFailureKind.notFound,
          );
        case PairingFailureKind.invalidRequest:
        case PairingFailureKind.protocol:
          _malformed();
        case PairingFailureKind.network:
          throw const ProjectOrganizerFailure(
            ProjectOrganizerFailureKind.network,
          );
        case PairingFailureKind.timeout:
          throw const ProjectOrganizerFailure(
            ProjectOrganizerFailureKind.timeout,
          );
        case PairingFailureKind.rateLimited:
          throw const ProjectOrganizerFailure(
            ProjectOrganizerFailureKind.rateLimited,
          );
        default:
          throw const ProjectOrganizerFailure(
            ProjectOrganizerFailureKind.unavailable,
          );
      }
    }
  }

  @override
  Future<ProjectOrganizerPage> load(
    ProjectOrganizerScope scope,
    ProjectOrganizerKind kind, {
    String? parentId,
    String? cursor,
    required int limit,
    ProjectOrganizerAssignee? assignee,
    ProjectOrganizerStatus? status,
  }) async {
    final stamp = _require(scope),
        call = ProjectOrganizerFixtureCall(
          scope: scope,
          kind: kind,
          parentId: parentId,
          cursor: cursor,
          limit: limit,
          assignee: assignee,
          status: status,
        );
    return _page(await _call(call, stamp), call);
  }

  @override
  Future<ProjectOrganizerRecord> detail(
    ProjectOrganizerScope scope,
    ProjectOrganizerKey key, {
    String? parentId,
  }) async {
    final stamp = _require(scope),
        call = ProjectOrganizerFixtureCall(
          scope: scope,
          kind: key.kind,
          id: key.id,
          parentId: parentId,
        );
    final item = _record(await _call(call, stamp), call);
    if (item.key != key) _malformed();
    return item;
  }

  ProjectOrganizerPage _page(
    Map<String, dynamic> data,
    ProjectOrganizerFixtureCall call,
  ) {
    _keys(data, {
      'project_id',
      'kind',
      'items',
      'limit',
      'has_more',
      'next_cursor',
    });
    final raw = data['items'],
        more = data['has_more'],
        next = data['next_cursor'];
    if (data['project_id'] is! int ||
        data['project_id'] != call.scope.projectId ||
        data['kind'] != call.kind.name ||
        data['limit'] is! int ||
        data['limit'] != call.limit ||
        raw is! List ||
        raw.length > call.limit ||
        more is! bool ||
        more != (next != null) ||
        (more && raw.length != call.limit) ||
        (next != null && (next is! String || !validProjectRecordId(next)))) {
      _malformed();
    }
    final items = <ProjectOrganizerRecord>[];
    String? last = call.cursor;
    for (final value in raw) {
      final item = _record(_object(value), call);
      if (last != null && item.id.compareTo(last) <= 0) _malformed();
      last = item.id;
      items.add(item);
    }
    if (next != null && (items.isEmpty || next != items.last.id)) _malformed();
    return ProjectOrganizerPage(
      scope: call.scope,
      kind: call.kind,
      limit: call.limit,
      items: items,
      cursor: call.cursor,
      nextCursor: next as String?,
      parentId: call.parentId,
      assignee: call.assignee,
      status: call.status,
    );
  }

  ProjectOrganizerRecord _record(
    Map<String, dynamic> data,
    ProjectOrganizerFixtureCall call,
  ) {
    _keys(data, {
      'project_id',
      'kind',
      'id',
      'ref',
      'title',
      'state',
      'rev',
      'creator',
      'created_at',
      'updated_at',
      'scope',
      'capability',
      if (call.kind == ProjectOrganizerKind.subtask) ...[
        'task_id',
        'inherited_assignee',
        'parent_rev',
      ] else ...[
        'assignee',
        'progress',
        if (call.kind == ProjectOrganizerKind.task) 'goal_id',
      ],
    });
    if (data['project_id'] is! int ||
        data['project_id'] != call.scope.projectId ||
        data['kind'] != call.kind.name ||
        data['scope'] != 'project' ||
        data['capability'] != 'project.organizer.read') {
      _malformed();
    }
    final kind = call.kind,
        id = _text(data['id']),
        status = _status(data['state']);
    final assignee = kind == ProjectOrganizerKind.subtask
        ? null
        : _assignee(data['assignee']);
    final goalId = kind == ProjectOrganizerKind.task
        ? _nullableId(data['goal_id'])
        : null;
    final taskId = kind == ProjectOrganizerKind.subtask
        ? _text(data['task_id'])
        : null;
    if (call.parentId != null &&
            (kind == ProjectOrganizerKind.task ? goalId : taskId) !=
                call.parentId ||
        call.assignee != null && assignee != call.assignee ||
        call.status != null && status != call.status) {
      _malformed();
    }
    final result = ProjectOrganizerRecord(
      scope: call.scope,
      kind: kind,
      id: id,
      ref: _text(data['ref']),
      title: _text(data['title']),
      status: status,
      revision: _positive(data['rev']),
      creator: _text(data['creator']),
      createdAt: _time(data['created_at']),
      updatedAt: _time(data['updated_at']),
      assignee: assignee,
      progress: kind == ProjectOrganizerKind.subtask
          ? null
          : _progress(_object(data['progress'])),
      goalId: goalId,
      taskId: taskId,
      inheritedAssignee: kind == ProjectOrganizerKind.subtask
          ? _assignee(data['inherited_assignee'])
          : null,
      parentRevision: kind == ProjectOrganizerKind.subtask
          ? _positive(data['parent_rev'])
          : null,
    );
    if (!result.valid) _malformed();
    return result;
  }
}

Never _malformed() =>
    throw const ProjectOrganizerFailure(ProjectOrganizerFailureKind.malformed);
int _projectId(Object? value) {
  if (value is! int || value < 1) {
    throw const ProjectOrganizerFailure(
      ProjectOrganizerFailureKind.invalidScope,
    );
  }
  return value;
}

int _positive(Object? value) {
  if (value is! int || value < 1) _malformed();
  return value;
}

int _count(Object? value) {
  if (value is! int || value < 0) _malformed();
  return value;
}

String _text(Object? value) {
  if (value is! String) _malformed();
  return value;
}

String? _nullableId(Object? value) {
  if (value == null) return null;
  final id = _text(value);
  if (!validProjectRecordId(id)) _malformed();
  return id;
}

Map<String, dynamic> _object(Object? value) {
  if (value is! Map<String, dynamic>) _malformed();
  return value;
}

void _keys(Map<String, dynamic> data, Set<String> keys) {
  if (data.length != keys.length || !data.keys.every(keys.contains)) {
    _malformed();
  }
}

ProjectOrganizerAssignee _assignee(Object? value) => switch (value) {
  'user' => ProjectOrganizerAssignee.user,
  'assistant' => ProjectOrganizerAssignee.assistant,
  _ => _malformed(),
};
ProjectOrganizerStatus _status(Object? value) => switch (value) {
  'active' => ProjectOrganizerStatus.active,
  'paused' => ProjectOrganizerStatus.paused,
  'todo' => ProjectOrganizerStatus.todo,
  'doing' => ProjectOrganizerStatus.doing,
  'blocked' => ProjectOrganizerStatus.blocked,
  'done' => ProjectOrganizerStatus.done,
  'cancelled' => ProjectOrganizerStatus.cancelled,
  _ => _malformed(),
};
DateTime _time(Object? value) {
  final text = _text(value);
  if (!RegExp(
    r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{6}\+00:00$',
  ).hasMatch(text)) {
    _malformed();
  }
  final d = DateTime.tryParse(text);
  if (d == null || !d.isUtc || d.year < 1) _malformed();
  final canonical =
      '${d.toIso8601String().substring(0, 23)}${d.microsecond.toString().padLeft(3, '0')}+00:00';
  if (canonical != text) _malformed();
  return d;
}

ProjectOrganizerProgress _progress(Map<String, dynamic> data) {
  // Exact v0.16 source is flat. Contract prose typo confirmed; do not accept
  // nested counts or alternate legacy schema.
  _keys(data, {
    'todo',
    'doing',
    'blocked',
    'done',
    'cancelled',
    'total',
    'included',
    'percent',
  });
  final percent = data['percent'];
  if (percent is! num) _malformed();
  final result = ProjectOrganizerProgress(
    todo: _count(data['todo']),
    doing: _count(data['doing']),
    blocked: _count(data['blocked']),
    done: _count(data['done']),
    cancelled: _count(data['cancelled']),
    total: _count(data['total']),
    included: _count(data['included']),
    percent: percent.toDouble(),
  );
  if (!result.valid) _malformed();
  return result;
}
