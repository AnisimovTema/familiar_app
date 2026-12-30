import 'dart:async';

import '../../mobile_pairing/domain/mobile_pairing.dart';
import '../domain/organizer_read.dart';

/// Synthetic out-of-band grant from the trusted fixture bootstrap. It
/// conveys no task mutation, project or owner proof capability. Assignment support is read classification only.
class OrganizerFixtureGrant {
  OrganizerFixtureGrant.fromFixtureMetadata(
    Map<String, dynamic> data, {
    this.ownershipMetadata = false,
  }) {
    if (data.length != 4 ||
        data['scope'] != 'personal' ||
        data['read'] != true ||
        data['assignment_supported'] != ownershipMetadata ||
        data['project_supported'] != false) {
      throw const OrganizerReadFailure(OrganizerReadFailureKind.invalidScope);
    }
  }
  final bool ownershipMetadata;
}

enum OrganizerFixtureRoute { list, detail, children, subtaskDetail }

/// Closed GET vocabulary, no method, body, raw URL, token or arbitrary route.
class OrganizerFixtureCall {
  OrganizerFixtureCall({
    required this.scope,
    required this.kind,
    required this.route,
    this.id,
    this.subtaskId,
    this.cursor,
    this.ownerFilter,
    this.limit = 20,
  }) {
    if (!scope.isPersonal) {
      throw const OrganizerReadFailure(OrganizerReadFailureKind.invalidScope);
    }
    final page =
        route == OrganizerFixtureRoute.list ||
        route == OrganizerFixtureRoute.children;
    if ((route == OrganizerFixtureRoute.list) != (id == null) ||
        (id != null && !_validId(id!)) ||
        (route == OrganizerFixtureRoute.subtaskDetail) != (subtaskId != null) ||
        (subtaskId != null &&
            (!_validId(subtaskId!) || kind != OrganizerReadKind.task)) ||
        (cursor != null && (!page || !_validId(cursor!))) ||
        (ownerFilter != null &&
            !(route == OrganizerFixtureRoute.list ||
                (route == OrganizerFixtureRoute.children &&
                    kind == OrganizerReadKind.goal))) ||
        limit < 1 ||
        limit > 100) {
      throw const OrganizerReadFailure(OrganizerReadFailureKind.malformed);
    }
  }
  final OrganizerReadScope scope;
  final OrganizerReadKind kind;
  final OrganizerFixtureRoute route;
  final int? id, subtaskId, cursor;
  final OrganizerReadOwner? ownerFilter;
  final int limit;
  static const _maxSafe = 9007199254740991;
  static bool _validId(int value) => value >= 1 && value <= _maxSafe;

  List<String> get path => [
    'organizer',
    'personal',
    kind == OrganizerReadKind.goal ? 'goals' : 'tasks',
    if (id != null) '$id',
    if (route == OrganizerFixtureRoute.children ||
        route == OrganizerFixtureRoute.subtaskDetail)
      kind == OrganizerReadKind.goal ? 'tasks' : 'subtasks',
    if (subtaskId != null) '$subtaskId',
  ];
  Map<String, String>? get params =>
      route == OrganizerFixtureRoute.list ||
          route == OrganizerFixtureRoute.children
      ? {
          'state': 'all',
          if (ownerFilter != null) 'assignee': ownerFilter!.name,
          'limit': '$limit',
          if (cursor != null)
            (route == OrganizerFixtureRoute.children &&
                        kind == OrganizerReadKind.task
                    ? 'after'
                    : 'before'):
                '$cursor',
        }
      : null;
}

typedef OrganizerFixtureWire =
    Future<Map<String, dynamic>> Function(OrganizerFixtureCall call);

/// Fixture-only Core organizer projection. Created with an already paired
/// pinned HTTPS client and an explicit, independent personal grant. No write.
class MobileOrganizerFixtureRepository implements OrganizerReadRepository {
  MobileOrganizerFixtureRepository({
    required OrganizerFixtureGrant grant,
    required OrganizerFixtureWire wire,
    required bool Function() sessionCurrent,
    required Stream<void> sessionInvalidations,
  }) : _wire = wire,
       _sessionCurrent = sessionCurrent,
       ownershipAvailable = grant.ownershipMetadata {
    _sessionChanges = sessionInvalidations.listen((_) {
      if (!_sessionCurrent()) _clear();
    });
  }
  final OrganizerFixtureWire _wire;
  final bool Function() _sessionCurrent;
  final _invalidations = StreamController<OrganizerReadScope>.broadcast(
    sync: true,
  );
  late final StreamSubscription<void> _sessionChanges;
  static const personal = OrganizerReadScope.personal();
  Object? _stamp = Object();
  bool _closed = false;

  @override
  final bool ownershipAvailable;
  @override
  Object? scopeStamp(OrganizerReadScope scope) {
    if (_closed || !_sessionCurrent()) {
      if (!_closed) _clear();
      return null;
    }
    return scope == personal ? _stamp : null;
  }

  @override
  Stream<OrganizerReadScope> get invalidatedScopes => _invalidations.stream;
  void _clear() {
    if (_stamp != null) {
      _stamp = null;
      if (!_closed) _invalidations.add(personal);
    }
  }

  Future<void> dispose() async {
    if (_closed) return;
    _clear();
    _closed = true;
    await _sessionChanges.cancel();
    await _invalidations.close();
  }

  Object _require(OrganizerReadScope scope) {
    final stamp = scopeStamp(scope);
    if (stamp == null) {
      throw const OrganizerReadFailure(OrganizerReadFailureKind.invalidScope);
    }
    return stamp;
  }

  void _still(OrganizerReadScope scope, Object stamp) {
    if (scopeStamp(scope) != stamp) {
      throw const OrganizerReadFailure(OrganizerReadFailureKind.revoked);
    }
  }

  Future<Map<String, dynamic>> _call(
    OrganizerFixtureCall call,
    Object stamp,
  ) async {
    _still(call.scope, stamp);
    try {
      final result = await _wire(call);
      _still(call.scope, stamp);
      return result;
    } on PairingFailure catch (failure) {
      _still(call.scope, stamp);
      switch (failure.kind) {
        case PairingFailureKind.unauthorized:
        case PairingFailureKind.forbidden:
          _clear();
          throw const OrganizerReadFailure(OrganizerReadFailureKind.revoked);
        case PairingFailureKind.notFound:
          if (call.route == OrganizerFixtureRoute.list) {
            _clear();
            throw const OrganizerReadFailure(OrganizerReadFailureKind.revoked);
          }
          // A detail 404 cannot distinguish missing item from grant revoke.
          // Recheck the exact already-granted personal collection, bounded.
          await _call(
            OrganizerFixtureCall(
              scope: call.scope,
              kind: call.kind,
              route: OrganizerFixtureRoute.list,
              limit: 1,
            ),
            stamp,
          );
          throw const OrganizerReadFailure(OrganizerReadFailureKind.notFound);
        case PairingFailureKind.invalidRequest:
        case PairingFailureKind.protocol:
          throw const OrganizerReadFailure(OrganizerReadFailureKind.malformed);
        default:
          throw const OrganizerReadFailure(
            OrganizerReadFailureKind.unavailable,
          );
      }
    }
  }

  @override
  Future<OrganizerReadPage> load(
    OrganizerReadScope scope,
    OrganizerReadKind kind, {
    OrganizerReadOwner? ownerFilter,
    required int? cursor,
    required int limit,
  }) async {
    if (ownerFilter != null && !ownershipAvailable) {
      throw const OrganizerReadFailure(OrganizerReadFailureKind.malformed);
    }
    final stamp = _require(scope);
    final call = OrganizerFixtureCall(
      scope: scope,
      kind: kind,
      route: OrganizerFixtureRoute.list,
      cursor: cursor,
      ownerFilter: ownerFilter,
      limit: limit,
    );
    final data = await _call(call, stamp);
    _keys(data, {'items', 'limit', 'has_more', 'next_cursor'});
    final rows = _rows(data, limit),
        items = rows
            .map(
              (row) => _item(
                row,
                scope,
                kind,
                ownershipAvailable: ownershipAvailable,
              ),
            )
            .toList();
    if (ownerFilter != null && items.any((item) => item.owner != ownerFilter)) {
      _protocol();
    }
    _cursor(data, items.map((i) => i.id).toList(), cursor, ascending: false);
    return OrganizerReadPage(
      scope: scope,
      kind: kind,
      cursor: cursor,
      ownerFilter: ownerFilter,
      nextCursor: data['next_cursor'] as int?,
      limit: limit,
      hasMore: data['has_more'] as bool,
      items: items,
    );
  }

  @override
  Future<OrganizerReadItem> detail(
    OrganizerReadScope scope,
    OrganizerReadKey key,
  ) async {
    final stamp = _require(scope);
    final data = await _call(
      OrganizerFixtureCall(
        scope: scope,
        kind: key.kind,
        route: OrganizerFixtureRoute.detail,
        id: key.id,
      ),
      stamp,
    );
    final item = _item(
      data,
      scope,
      key.kind,
      detail: true,
      ownershipAvailable: ownershipAvailable,
    );
    if (item.key != key) _protocol();
    return item;
  }

  @override
  Future<OrganizerReadChildrenPage> children(
    OrganizerReadScope scope,
    OrganizerReadKey key, {
    required int? cursor,
    required int limit,
  }) async {
    final stamp = _require(scope);
    final data = await _call(
      OrganizerFixtureCall(
        scope: scope,
        kind: key.kind,
        route: OrganizerFixtureRoute.children,
        id: key.id,
        cursor: cursor,
        limit: limit,
      ),
      stamp,
    );
    _keys(data, {
      'items',
      'limit',
      'has_more',
      'next_cursor',
      'parent_id',
      'parent_rev',
      'parent_state',
      if (ownershipAvailable) 'parent_ownership',
      'progress',
    });
    if (_id(data['parent_id']) != key.id) _protocol();
    final rows = _rows(data, limit);
    final taskParent = key.kind == OrganizerReadKind.task;
    final items = <OrganizerReadChild>[];
    for (final row in rows) {
      if (taskParent) {
        items.add(_subtask(row, key.id));
      } else {
        final task = _item(
          row,
          scope,
          OrganizerReadKind.task,
          ownershipAvailable: ownershipAvailable,
        );
        if (task.goalId != key.id) _protocol();
        items.add(
          OrganizerReadChild(
            id: task.id,
            ref: task.ref,
            title: task.title,
            status: task.status,
            revision: task.revision,
            ownership: task.ownership,
          ),
        );
      }
    }
    _cursor(
      data,
      items.map((i) => i.id).toList(),
      cursor,
      ascending: taskParent,
    );
    return OrganizerReadChildrenPage(
      scope: scope,
      parent: key,
      parentRevision: _id(data['parent_rev']),
      parentState: _status(data['parent_state'], key.kind),
      parentOwnership: ownershipAvailable
          ? _ownership(data['parent_ownership'], scope, _id(data['parent_rev']))
          : null,
      progress: _progress(data['progress']),
      cursor: cursor,
      nextCursor: data['next_cursor'] as int?,
      limit: limit,
      hasMore: data['has_more'] as bool,
      items: items,
    );
  }

  Future<OrganizerReadChild> subtaskDetail(
    OrganizerReadScope scope,
    int taskId,
    int subtaskId,
  ) async {
    final stamp = _require(scope);
    final data = await _call(
      OrganizerFixtureCall(
        scope: scope,
        kind: OrganizerReadKind.task,
        route: OrganizerFixtureRoute.subtaskDetail,
        id: taskId,
        subtaskId: subtaskId,
      ),
      stamp,
    );
    final child = _subtask(data, taskId);
    if (child.id != subtaskId) _protocol();
    return child;
  }

  static const _base = {
    'id',
    'ref',
    'title',
    'state',
    'rev',
    'created_at',
    'updated_at',
  };
  static OrganizerReadItem _item(
    Object? raw,
    OrganizerReadScope scope,
    OrganizerReadKind kind, {
    bool detail = false,
    required bool ownershipAvailable,
  }) {
    final value = _object(raw), task = kind == OrganizerReadKind.task;
    _keys(value, {
      ..._base,
      'progress',
      if (ownershipAvailable) 'ownership',
      if (task) ...{'goal_id', 'due_date'},
      if (detail) ...(task ? {'next_step', 'note'} : {'criterion'}),
    });
    final id = _id(value['id']), ref = _text(value['ref']);
    if (ref != '${task ? 'T' : 'G'}$id') _protocol();
    final created = _dateTime(value['created_at']),
        updated = _dateTime(value['updated_at']);
    if (updated.isBefore(created)) _protocol();
    return OrganizerReadItem(
      scope: scope,
      id: id,
      kind: kind,
      ref: ref,
      title: _requiredTitle(value['title']),
      status: _status(value['state'], kind),
      revision: _id(value['rev']),
      ownership: ownershipAvailable
          ? _ownership(value['ownership'], scope, _id(value['rev']))
          : null,
      createdAt: created,
      updatedAt: updated,
      progress: _progress(value['progress']),
      goalId: task && value['goal_id'] != null ? _id(value['goal_id']) : null,
      dueDate: task && value['due_date'] != null
          ? _date(value['due_date'])
          : null,
      nextStep: detail && task ? _text(value['next_step']) : null,
      note: detail && task ? _text(value['note']) : null,
      criterion: detail && !task ? _text(value['criterion']) : null,
    );
  }

  static OrganizerReadOwnership _ownership(
    Object? raw,
    OrganizerReadScope scope,
    int recordRevision,
  ) {
    final value = _object(raw);
    _keys(value, {
      'scope',
      'project_id',
      'assignee',
      'metadata_rev',
      'provenance',
      'classified_by',
      'classified_at',
      'source_record_rev',
    });
    if (!scope.isPersonal ||
        value['scope'] != 'personal' ||
        value['project_id'] != null) {
      _protocol();
    }
    final owner = OrganizerReadOwner.values
        .where((owner) => owner.name == value['assignee'])
        .firstOrNull;
    final provenance = switch (value['provenance']) {
      'legacy_unclassified' => OrganizerOwnershipProvenance.legacyUnclassified,
      'owner_adopted' => OrganizerOwnershipProvenance.ownerAdopted,
      _ => null,
    };
    if (owner == null || provenance == null) _protocol();
    final ownership = OrganizerReadOwnership(
      scope: scope,
      assignee: owner,
      metadataRevision: _count(value['metadata_rev']),
      provenance: provenance,
      classifiedBy: value['classified_by'] == null
          ? null
          : _text(value['classified_by']),
      classifiedAt: value['classified_at'] == null
          ? null
          : _classificationDate(value['classified_at']),
      sourceRecordRevision: value['source_record_rev'] == null
          ? null
          : _id(value['source_record_rev']),
    );
    if (!ownership.validFor(scope, recordRevision)) _protocol();
    return ownership;
  }

  static DateTime _classificationDate(Object? raw) {
    final text = _text(raw);
    if (!RegExp(
      r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{6}\+00:00$',
    ).hasMatch(text)) {
      _protocol();
    }
    final date = DateTime.tryParse(text);
    if (date == null ||
        !date.isUtc ||
        date.year != int.parse(text.substring(0, 4)) ||
        date.month != int.parse(text.substring(5, 7)) ||
        date.day != int.parse(text.substring(8, 10)) ||
        date.hour != int.parse(text.substring(11, 13)) ||
        date.minute != int.parse(text.substring(14, 16)) ||
        date.second != int.parse(text.substring(17, 19)) ||
        date.millisecond * 1000 + date.microsecond !=
            int.parse(text.substring(20, 26))) {
      _protocol();
    }
    return date;
  }

  static OrganizerReadChild _subtask(Object? raw, int parentId) {
    final value = _object(raw);
    _keys(value, {..._base, 'task_id'});
    final id = _id(value['id']), ref = _text(value['ref']);
    if (ref != 'ST$id' || _id(value['task_id']) != parentId) _protocol();
    final created = _dateTime(value['created_at']),
        updated = _dateTime(value['updated_at']);
    if (updated.isBefore(created)) _protocol();
    return OrganizerReadChild(
      id: id,
      ref: ref,
      title: _requiredTitle(value['title']),
      status: _status(value['state'], OrganizerReadKind.task),
      revision: _id(value['rev']),
    );
  }

  static OrganizerReadProgress _progress(Object? raw) {
    final value = _object(raw);
    _keys(value, {
      'todo',
      'doing',
      'blocked',
      'done',
      'cancelled',
      'total',
      'included',
      'percent',
    });
    final counts = value;

    final percent = value['percent'];
    if (percent is! num) _protocol();
    final result = OrganizerReadProgress(
      todo: _count(counts['todo']),
      doing: _count(counts['doing']),
      blocked: _count(counts['blocked']),
      done: _count(counts['done']),
      cancelled: _count(counts['cancelled']),
      total: _count(value['total']),
      included: _count(value['included']),
      percent: percent.toDouble(),
    );
    if (!result.valid) _protocol();
    return result;
  }

  static List<dynamic> _rows(Map<String, dynamic> data, int limit) {
    final rows = data['items'];
    if (data['limit'] is! int ||
        data['limit'] != limit ||
        data['has_more'] is! bool ||
        rows is! List ||
        rows.length > limit ||
        (data['has_more'] == true && rows.length != limit)) {
      _protocol();
    }
    return rows;
  }

  static void _cursor(
    Map<String, dynamic> page,
    List<int> ids,
    int? cursor, {
    required bool ascending,
  }) {
    final more = page['has_more'] as bool, next = page['next_cursor'];
    if (more
        ? (next is! int || ids.isEmpty || next != ids.last)
        : next != null) {
      _protocol();
    }
    int? previous = cursor;
    for (final id in ids) {
      if (previous != null && (ascending ? id <= previous : id >= previous)) {
        _protocol();
      }
      previous = id;
    }
  }

  static OrganizerReadStatus _status(Object? raw, OrganizerReadKind kind) {
    if (raw is! String) _protocol();
    final status = OrganizerReadStatus.values
        .where((s) => s.name == raw)
        .firstOrNull;
    if (status == null || !validOrganizerStatus(kind, status)) _protocol();
    return status;
  }

  static int _id(Object? raw) {
    if (raw is! int || !OrganizerFixtureCall._validId(raw)) _protocol();
    return raw;
  }

  static int _count(Object? raw) {
    if (raw is! int || raw < 0 || raw > OrganizerFixtureCall._maxSafe) {
      _protocol();
    }
    return raw;
  }

  static String _text(Object? raw) {
    if (raw is! String || raw.length > 100000 || raw.contains('\u0000')) {
      _protocol();
    }
    final units = raw.codeUnits;
    for (var i = 0; i < units.length; i++) {
      final unit = units[i];
      if (unit >= 0xd800 && unit <= 0xdbff) {
        if (++i >= units.length || units[i] < 0xdc00 || units[i] > 0xdfff) {
          _protocol();
        }
      } else if (unit >= 0xdc00 && unit <= 0xdfff) {
        _protocol();
      }
    }
    return raw;
  }

  static String _requiredTitle(Object? raw) {
    final text = _text(raw);
    if (text.trim().isEmpty) _protocol();
    return text;
  }

  static DateTime _dateTime(Object? raw) {
    final text = _text(raw);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$').hasMatch(text)) {
      _protocol();
    }
    final value = DateTime.tryParse('${text.replaceFirst(' ', 'T')}Z');
    if (value == null ||
        !value.isUtc ||
        value.year != int.parse(text.substring(0, 4)) ||
        value.month != int.parse(text.substring(5, 7)) ||
        value.day != int.parse(text.substring(8, 10)) ||
        value.hour != int.parse(text.substring(11, 13)) ||
        value.minute != int.parse(text.substring(14, 16)) ||
        value.second != int.parse(text.substring(17, 19))) {
      _protocol();
    }
    return value;
  }

  static DateTime _date(Object? raw) {
    final text = _text(raw);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) _protocol();
    return _dateTime('$text 00:00:00');
  }

  static Map<String, dynamic> _object(Object? raw) {
    if (raw is! Map<String, dynamic>) _protocol();
    return raw;
  }

  static void _keys(Map<String, dynamic> data, Set<String> keys) {
    if (data.length != keys.length || !data.keys.every(keys.contains)) {
      _protocol();
    }
  }

  static Never _protocol() =>
      throw const OrganizerReadFailure(OrganizerReadFailureKind.malformed);
}
