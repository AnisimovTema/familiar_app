import 'dart:async';

import '../../mobile_pairing/domain/mobile_pairing.dart';
import '../domain/notes_sync.dart';
import '../domain/quick_notes.dart';

/// Synthetic out-of-band grant, explicitly NOT derived from chat membership or
/// a PIN. Server authorization remains decisive.
class NotesFixtureGrant {
  const NotesFixtureGrant({required this.scope, required this.write});
  final QuickNoteScope scope;
  final bool write;
}

enum NotesFixtureRoute { list, detail, history, submit, receipt }

/// Closed route vocabulary. No arbitrary URL, body, method or credentials.
class NotesFixtureCall {
  NotesFixtureCall({
    required this.scope,
    required this.route,
    this.id,
    this.command,
    this.query = '',
    this.limit = 20,
    this.offset = 0,
    this.archived = false,
  }) {
    _scopeId(scope);
    if ((route == NotesFixtureRoute.submit) != (command != null) ||
        (command != null && command!.scope != scope) ||
        (command != null &&
            command!.draft?.format == QuickNoteFormat.markdown) ||
        ({
              NotesFixtureRoute.detail,
              NotesFixtureRoute.history,
              NotesFixtureRoute.receipt,
            }.contains(route) !=
            (id != null)) ||
        (id != null && !_id.hasMatch(id!)) ||
        query.length > 500 ||
        !_validText(query) ||
        limit < 1 ||
        limit > 100 ||
        offset < 0 ||
        offset > 1000000) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidDraft);
    }
    command?.validate();
    if (command?.draft != null &&
        (!_validText(command!.draft!.title) ||
            !_validText(command!.draft!.body))) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidDraft);
    }
    if (command?.noteId != null && !_id.hasMatch(command!.noteId!)) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidDraft);
    }
    if (command?.expectedRevision != null &&
        command!.expectedRevision! >= _maxSafe) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidDraft);
    }
  }

  final QuickNoteScope scope;
  final NotesFixtureRoute route;
  final String? id;
  final NotesMutation? command;
  final String query;
  final int limit, offset;
  final bool archived;
  static final _id = RegExp(r'^[0-9a-f]{32}$');
  static const _maxSafe = 9007199254740991;

  static bool _validText(String value) {
    final units = value.codeUnits;
    for (var index = 0; index < units.length; index++) {
      final unit = units[index];
      if (unit == 0) return false;
      if (unit >= 0xd800 && unit <= 0xdbff) {
        if (++index >= units.length ||
            units[index] < 0xdc00 ||
            units[index] > 0xdfff) {
          return false;
        }
      } else if (unit >= 0xdc00 && unit <= 0xdfff) {
        return false;
      }
    }
    return true;
  }

  static int? _scopeId(QuickNoteScope scope) {
    final raw = scope.projectId;
    if (raw == null) return null;
    final value = int.tryParse(raw);
    if (value == null || value < 1 || value > _maxSafe || raw != '$value') {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidScope);
    }
    return value;
  }

  String get method => route == NotesFixtureRoute.submit ? 'POST' : 'GET';
  List<String> get path => [
    'notes',
    if (scope.isPersonal) 'personal' else ...['projects', scope.projectId!],
    if (route == NotesFixtureRoute.submit || route == NotesFixtureRoute.receipt)
      'operations',
    ?id,
    if (route == NotesFixtureRoute.history) 'history',
  ];
  Map<String, String>? get params => switch (route) {
    NotesFixtureRoute.list => {
      'query': query,
      'limit': '$limit',
      'offset': '$offset',
      'archive': archived ? 'archived' : 'active',
    },
    NotesFixtureRoute.history => {'limit': '$limit', 'offset': '$offset'},
    NotesFixtureRoute.detail => {
      'include_archived': archived ? 'true' : 'false',
    },
    _ => null,
  };
  Map<String, Object?>? get body => command == null
      ? null
      : {
          'operation_id': command!.operationId,
          'kind': command!.kind.name,
          if (command!.noteId != null) 'note_id': command!.noteId,
          if (command!.expectedRevision != null)
            'expected_rev': command!.expectedRevision,
          if (command!.draft != null) 'title': command!.draft!.title,
          if (command!.draft != null) 'body': command!.draft!.body,
        };
}

typedef NotesFixtureWire =
    Future<Map<String, dynamic>> Function(NotesFixtureCall call);

class NotesHistoryRevision {
  const NotesHistoryRevision({
    required this.revision,
    required this.draft,
    required this.updatedAt,
    required this.archived,
  });
  final int revision;
  final QuickNoteDraft draft;
  final DateTime updatedAt;
  final bool archived;
}

class NotesHistoryPage {
  NotesHistoryPage({
    required List<NotesHistoryRevision> items,
    required this.offset,
    required this.limit,
    required this.hasMore,
  }) : items = List.unmodifiable(items);
  final List<NotesHistoryRevision> items;
  final int offset, limit;
  final bool hasMore;
}

/// Fixture-only protocol adapter. Created by the already-paired pinned TLS
/// client; no token, endpoint or production switch exposed in UI.
class MobileNotesFixtureRepository implements AsyncQuickNotesRepository {
  MobileNotesFixtureRepository({
    required List<NotesFixtureGrant> grants,
    required NotesFixtureWire wire,
    required bool Function() sessionCurrent,
    required Stream<void> sessionInvalidations,
  }) : _wire = wire,
       _sessionCurrent = sessionCurrent {
    for (final grant in grants) {
      NotesFixtureCall._scopeId(grant.scope);
      if (_stamps.containsKey(grant.scope)) {
        throw const QuickNoteFailure(QuickNoteFailureKind.invalidScope);
      }
      _stamps[grant.scope] = Object();
      if (grant.write) _writable.add(grant.scope);
    }
    _sessionChanges = sessionInvalidations.listen((_) {
      if (!_sessionCurrent()) _clearAll();
    });
  }

  final NotesFixtureWire _wire;
  final bool Function() _sessionCurrent;
  final _stamps = <QuickNoteScope, Object>{};
  final _writable = <QuickNoteScope>{};
  final _invalidations = StreamController<QuickNoteScope>.broadcast(sync: true);
  late final StreamSubscription<void> _sessionChanges;
  bool _closed = false;
  @override
  bool get isDemo => false;
  @override
  Object? scopeStamp(QuickNoteScope scope) {
    if (_closed || !_sessionCurrent()) {
      if (!_closed) _clearAll();
      return null;
    }
    return _stamps[scope];
  }

  @override
  bool canWrite(QuickNoteScope scope) =>
      scopeStamp(scope) != null && _writable.contains(scope);
  @override
  Stream<QuickNoteScope> get invalidatedScopes => _invalidations.stream;
  void _clear(QuickNoteScope scope) {
    if (_stamps.remove(scope) != null && !_closed) _invalidations.add(scope);
    _writable.remove(scope);
  }

  void _clearAll() {
    for (final scope in _stamps.keys.toList()) {
      _clear(scope);
    }
  }

  Future<void> dispose() async {
    if (_closed) return;
    _clearAll();
    _closed = true;
    await _sessionChanges.cancel();
    await _invalidations.close();
  }

  Object _require(QuickNoteScope scope, {bool write = false}) {
    final stamp = scopeStamp(scope);
    if (stamp == null || (write && !canWrite(scope))) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidScope);
    }
    return stamp;
  }

  void _still(QuickNoteScope scope, Object stamp) {
    if (scopeStamp(scope) != stamp) {
      throw const QuickNoteFailure(QuickNoteFailureKind.revoked);
    }
  }

  Future<Map<String, dynamic>> _call(
    NotesFixtureCall call,
    Object stamp,
  ) async {
    _still(call.scope, stamp);
    try {
      final result = await _wire(call);
      _still(call.scope, stamp);
      return result;
    } on PairingFailure catch (failure) {
      _still(call.scope, stamp);
      final mutating = call.route == NotesFixtureRoute.submit;
      final recovering = call.route == NotesFixtureRoute.receipt;
      switch (failure.kind) {
        case PairingFailureKind.unauthorized:
          _clearAll();
          throw const QuickNoteFailure(QuickNoteFailureKind.revoked);
        case PairingFailureKind.forbidden:
          _clear(call.scope);
          throw const QuickNoteFailure(QuickNoteFailureKind.revoked);
        case PairingFailureKind.notFound:
          // Collection 404 means scope disappeared. Detail 404 may just be
          // absent note. Receipt 404 cannot establish that a write failed.
          if (call.route == NotesFixtureRoute.list || mutating) {
            _clear(call.scope);
            throw const QuickNoteFailure(QuickNoteFailureKind.revoked);
          }
          if (recovering) {
            await _call(
              NotesFixtureCall(
                scope: call.scope,
                route: NotesFixtureRoute.list,
                limit: 1,
              ),
              stamp,
            );
            throw const QuickNoteFailure(QuickNoteFailureKind.unconfirmed);
          }
          throw const QuickNoteFailure(QuickNoteFailureKind.notFound);
        case PairingFailureKind.conflict:
          throw const QuickNoteFailure(QuickNoteFailureKind.conflict);
        case PairingFailureKind.invalidRequest:
          throw const QuickNoteFailure(QuickNoteFailureKind.invalidDraft);
        case PairingFailureKind.rateLimited:
          throw const QuickNoteFailure(QuickNoteFailureKind.unavailable);
        default:
          throw QuickNoteFailure(
            mutating || recovering
                ? QuickNoteFailureKind.unconfirmed
                : QuickNoteFailureKind.unavailable,
          );
      }
    }
  }

  @override
  Future<QuickNotesPage> list(
    QuickNoteScope scope, {
    required String query,
    required int limit,
    required bool archived,
  }) async {
    if (limit < 1 || limit > 1000 || query.length > 120) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidDraft);
    }
    final stamp = _require(scope);
    final items = <QuickNote>[], ids = <String>{};
    var more = true, bodyBudget = 0;
    while (items.length < limit && more) {
      final pageLimit = (limit - items.length).clamp(1, 20),
          offset = items.length;
      final call = NotesFixtureCall(
        scope: scope,
        route: NotesFixtureRoute.list,
        query: query,
        limit: pageLimit,
        offset: offset,
        archived: archived,
      );
      final data = await _call(call, stamp);
      final rows = _pageRows(data, offset, pageLimit);
      more = data['has_more'] as bool;
      for (final row in rows) {
        final note = _note(row, scope);
        bodyBudget += note.draft.body.length;
        if (note.archived != archived ||
            !ids.add(note.id) ||
            bodyBudget > 2000000) {
          _protocol();
        }
        items.add(note);
      }
    }
    _still(scope, stamp);
    return QuickNotesPage(
      scope: scope,
      query: query,
      limit: limit,
      items: items,
      archived: archived,
      serverHasMore: more,
    );
  }

  @override
  Future<NotesReceipt> submit(NotesMutation command) async {
    final stamp = _require(command.scope, write: true);
    final call = NotesFixtureCall(
      scope: command.scope,
      route: NotesFixtureRoute.submit,
      command: command,
    );
    final data = await _call(call, stamp);
    return _receipt(data, command);
  }

  @override
  Future<NotesReceipt> recover(NotesMutation command) async {
    final stamp = _require(command.scope, write: true);
    command.validate();
    final data = await _call(
      NotesFixtureCall(
        scope: command.scope,
        route: NotesFixtureRoute.receipt,
        id: command.operationId,
      ),
      stamp,
    );
    return _receipt(data, command);
  }

  Future<QuickNote> loadDetail(
    QuickNoteScope scope,
    String noteId, {
    bool includeArchived = false,
  }) async {
    final stamp = _require(scope);
    final data = await _call(
      NotesFixtureCall(
        scope: scope,
        route: NotesFixtureRoute.detail,
        id: noteId,
        archived: includeArchived,
      ),
      stamp,
    );
    final note = _note(data, scope);
    if (note.id != noteId || (!includeArchived && note.archived)) _protocol();
    return note;
  }

  Future<NotesHistoryPage> loadHistory(
    QuickNoteScope scope,
    String noteId, {
    int limit = 20,
    int offset = 0,
  }) async {
    final stamp = _require(scope);
    final data = await _call(
      NotesFixtureCall(
        scope: scope,
        route: NotesFixtureRoute.history,
        id: noteId,
        limit: limit,
        offset: offset,
      ),
      stamp,
    );
    final rows = _pageRows(data, offset, limit),
        items = <NotesHistoryRevision>[];
    final ids = <int>{};
    for (final row in rows) {
      final value = _object(row);
      _keys(value, {'rev', 'title', 'body', 'updated_at', 'archived'});
      final rev = _revision(value['rev']);
      if (!ids.add(rev) || value['archived'] is! bool) _protocol();
      items.add(
        NotesHistoryRevision(
          revision: rev,
          draft: _draft(value),
          updatedAt: _date(value['updated_at']),
          archived: value['archived'] as bool,
        ),
      );
    }
    return NotesHistoryPage(
      items: items,
      offset: offset,
      limit: limit,
      hasMore: data['has_more'] as bool,
    );
  }

  static NotesReceipt _receipt(
    Map<String, dynamic> data,
    NotesMutation command,
  ) {
    _keys(data, {'operation_id', 'kind', 'note'});
    if (data['operation_id'] != command.operationId ||
        data['kind'] != command.kind.name) {
      _protocol();
    }
    final receipt = NotesReceipt(
      operationId: command.operationId,
      kind: command.kind,
      note: _note(data['note'], command.scope),
    );
    receipt.validateFor(command);
    return receipt;
  }

  static List<dynamic> _pageRows(
    Map<String, dynamic> data,
    int offset,
    int limit,
  ) {
    _keys(data, {'items', 'limit', 'offset', 'has_more'});
    final rows = data['items'];
    if (data['limit'] is! int ||
        data['offset'] is! int ||
        data['limit'] != limit ||
        data['offset'] != offset ||
        data['has_more'] is! bool ||
        rows is! List ||
        rows.length > limit ||
        (data['has_more'] == true && rows.length != limit)) {
      _protocol();
    }
    return rows;
  }

  static QuickNote _note(Object? raw, QuickNoteScope scope) {
    final data = _object(raw);
    _keys(data, {
      'id',
      'title',
      'body',
      'project_id',
      'created_at',
      'updated_at',
      'rev',
      'archived',
    });
    final id = data['id'];
    final project = data['project_id'];
    if (id is! String ||
        !NotesFixtureCall._id.hasMatch(id) ||
        (scope.isPersonal
            ? project != null
            : project is! int || project != NotesFixtureCall._scopeId(scope)) ||
        data['archived'] is! bool) {
      _protocol();
    }
    final created = _date(data['created_at']),
        updated = _date(data['updated_at']);
    if (updated.isBefore(created)) _protocol();
    return QuickNote(
      id: id,
      scope: scope,
      draft: _draft(data),
      createdAt: created,
      updatedAt: updated,
      revision: _revision(data['rev']),
      archived: data['archived'] as bool,
    );
  }

  static QuickNoteDraft _draft(Map<String, dynamic> data) {
    final title = data['title'], body = data['body'];
    if (title is! String ||
        body is! String ||
        title.runes.length > 200 ||
        body.runes.length > 100000 ||
        !NotesFixtureCall._validText(title) ||
        !NotesFixtureCall._validText(body) ||
        (title.trim().isEmpty && body.trim().isEmpty)) {
      _protocol();
    }
    return QuickNoteDraft(title: title, body: body);
  }

  static int _revision(Object? value) {
    if (value is! int || value < 1 || value > NotesFixtureCall._maxSafe) {
      _protocol();
    }
    return value;
  }

  static DateTime _date(Object? value) {
    if (value is! String ||
        !RegExp(
          r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{6}\+00:00$',
        ).hasMatch(value)) {
      _protocol();
    }
    final date = DateTime.tryParse(value);
    if (date == null ||
        !date.isUtc ||
        date.year != int.parse(value.substring(0, 4)) ||
        date.month != int.parse(value.substring(5, 7)) ||
        date.day != int.parse(value.substring(8, 10)) ||
        date.hour != int.parse(value.substring(11, 13)) ||
        date.minute != int.parse(value.substring(14, 16)) ||
        date.second != int.parse(value.substring(17, 19))) {
      _protocol();
    }
    return date;
  }

  static Map<String, dynamic> _object(Object? value) {
    if (value is! Map<String, dynamic>) _protocol();
    return value;
  }

  static void _keys(Map<String, dynamic> value, Set<String> keys) {
    if (value.length != keys.length || !value.keys.every(keys.contains)) {
      _protocol();
    }
  }

  static Never _protocol() =>
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidReceipt);
}
