import 'dart:async';
import 'dart:convert';
import '../../mobile_pairing/domain/mobile_pairing.dart';
import '../domain/schedule.dart';
import '../domain/schedule_read.dart';

/// Separate synthetic grant metadata. Chat authority does not imply schedule.
class ScheduleFixtureGrant {
  ScheduleFixtureGrant.fromFixtureMetadata(Map<String, dynamic> data) {
    if (data.length != 4 ||
        data['scope'] != 'personal' ||
        data['read'] != true ||
        data['provider_sync_supported'] != false ||
        data['project_supported'] != false) {
      throw const ScheduleReadFailure(ScheduleReadFailureKind.invalidScope);
    }
  }
}

enum ScheduleFixtureCollection { reminders, events, calendar }

/// GET-only closed vocabulary. No arbitrary path, method, body or bearer.
class ScheduleFixtureCall {
  ScheduleFixtureCall({
    required this.scope,
    required this.collection,
    this.id,
    this.cursor,
    this.limit = 20,
    this.state,
    this.fromDay,
    this.untilDay,
  }) {
    if (scope != const ScheduleReadScope.personal()) {
      throw const ScheduleReadFailure(ScheduleReadFailureKind.invalidScope);
    }
    if (limit < 1 ||
        limit > 100 ||
        (id != null &&
            (id! < 1 ||
                collection == ScheduleFixtureCollection.calendar ||
                cursor != null ||
                state != null ||
                fromDay != null ||
                untilDay != null)) ||
        (cursor != null && !_validCursor(cursor!)) ||
        (state == ScheduleReadStatus.planned &&
            collection == ScheduleFixtureCollection.reminders) ||
        ((fromDay == null) != (untilDay == null))) {
      _malformed();
    }
    if (fromDay != null) {
      final start = _day(fromDay!), end = _day(untilDay!);
      if (!end.isAfter(start) || end.difference(start).inDays > 366) {
        _malformed();
      }
    }
  }
  final ScheduleReadScope scope;
  final ScheduleFixtureCollection collection;
  final int? id;
  final String? cursor, fromDay, untilDay;
  final int limit;
  final ScheduleReadStatus? state;
  List<String> get path => [
    'schedule',
    'personal',
    collection.name,
    if (id != null) '$id',
  ];
  Map<String, String>? get params => id != null
      ? null
      : {
          'state': state?.name ?? 'all',
          'limit': '$limit',
          'cursor': ?cursor,
          'from_day': ?fromDay,
          'until_day': ?untilDay,
        };
}

typedef ScheduleFixtureWire =
    Future<Map<String, dynamic>> Function(ScheduleFixtureCall call);

class ScheduleCalendarPage {
  ScheduleCalendarPage({
    required List<ScheduleReadItem> items,
    required this.nextCursor,
  }) : items = List.unmodifiable(items);
  final List<ScheduleReadItem> items;
  final String? nextCursor;
}

/// Only synthetic Core HTTPS fixtures. No provider authority, calendar write,
/// reminder registration, mutation, token exposure or legacy fallback.
class MobileScheduleFixtureRepository implements ScheduleReadRepository {
  MobileScheduleFixtureRepository({
    required ScheduleFixtureGrant grant,
    required ScheduleFixtureWire wire,
    required bool Function() sessionCurrent,
    required Stream<void> sessionInvalidations,
  }) : _wire = wire,
       _sessionCurrent = sessionCurrent {
    _sessionChanges = sessionInvalidations.listen((_) {
      if (!_sessionCurrent()) _clear();
    });
  }
  final ScheduleFixtureWire _wire;
  final bool Function() _sessionCurrent;
  final _invalidations = StreamController<ScheduleReadScope>.broadcast(
    sync: true,
  );
  late final StreamSubscription<void> _sessionChanges;
  static const personal = ScheduleReadScope.personal();
  Object? _stamp = Object();
  bool _closed = false;
  @override
  Object? scopeStamp(ScheduleReadScope scope) {
    if (_closed || !_sessionCurrent()) {
      if (!_closed) _clear();
      return null;
    }
    return scope == personal ? _stamp : null;
  }

  @override
  Stream<ScheduleReadScope> get invalidatedScopes => _invalidations.stream;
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

  Object _require(ScheduleReadScope scope) {
    final stamp = scopeStamp(scope);
    if (stamp == null) {
      throw const ScheduleReadFailure(ScheduleReadFailureKind.invalidScope);
    }
    return stamp;
  }

  void _still(ScheduleReadScope scope, Object stamp) {
    if (scopeStamp(scope) != stamp) {
      throw const ScheduleReadFailure(ScheduleReadFailureKind.revoked);
    }
  }

  Future<Map<String, dynamic>> _call(
    ScheduleFixtureCall call,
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
          throw const ScheduleReadFailure(ScheduleReadFailureKind.revoked);
        case PairingFailureKind.notFound:
          if (call.id == null) {
            _clear();
            throw const ScheduleReadFailure(ScheduleReadFailureKind.revoked);
          }
          await _call(
            ScheduleFixtureCall(
              scope: call.scope,
              collection: call.collection,
              limit: 1,
            ),
            stamp,
          );
          throw const ScheduleReadFailure(ScheduleReadFailureKind.notFound);
        case PairingFailureKind.invalidRequest:
        case PairingFailureKind.protocol:
          _malformed();
        case PairingFailureKind.network:
          throw const ScheduleReadFailure(ScheduleReadFailureKind.network);
        case PairingFailureKind.timeout:
          throw const ScheduleReadFailure(ScheduleReadFailureKind.timeout);
        case PairingFailureKind.rateLimited:
          throw const ScheduleReadFailure(ScheduleReadFailureKind.rateLimited);
        default:
          throw const ScheduleReadFailure(ScheduleReadFailureKind.unavailable);
      }
    }
  }

  ScheduleFixtureCollection _collection(ScheduleKind kind) =>
      kind == ScheduleKind.reminder
      ? ScheduleFixtureCollection.reminders
      : ScheduleFixtureCollection.events;
  @override
  Future<ScheduleReadPage> load(
    ScheduleReadScope scope,
    ScheduleKind kind, {
    String? cursor,
    required int limit,
    ScheduleReadStatus? state,
    String? fromDay,
    String? untilDay,
  }) async {
    final stamp = _require(scope),
        call = ScheduleFixtureCall(
          scope: scope,
          collection: _collection(kind),
          cursor: cursor,
          limit: limit,
          state: state,
          fromDay: fromDay,
          untilDay: untilDay,
        );
    final parsed = _page(await _call(call, stamp), call);
    return ScheduleReadPage(
      scope: scope,
      kind: kind,
      cursor: cursor,
      limit: limit,
      items: parsed.items,
      nextCursor: parsed.nextCursor,
    );
  }

  Future<ScheduleReadItem> detail(
    ScheduleReadScope scope,
    ScheduleKind kind,
    int id,
  ) async {
    final stamp = _require(scope),
        call = ScheduleFixtureCall(
          scope: scope,
          collection: _collection(kind),
          id: id,
        );
    final item = _item(await _call(call, stamp), call);
    if (item.id != '$id') _malformed();
    return item;
  }

  /// Combined local schedule projection only, never a provider calendar.
  Future<ScheduleCalendarPage> calendar(
    ScheduleReadScope scope, {
    String? cursor,
    required int limit,
    ScheduleReadStatus? state,
    String? fromDay,
    String? untilDay,
  }) async {
    final stamp = _require(scope),
        call = ScheduleFixtureCall(
          scope: scope,
          collection: ScheduleFixtureCollection.calendar,
          cursor: cursor,
          limit: limit,
          state: state,
          fromDay: fromDay,
          untilDay: untilDay,
        );
    return _page(await _call(call, stamp), call);
  }

  ScheduleCalendarPage _page(
    Map<String, dynamic> data,
    ScheduleFixtureCall call,
  ) {
    _keys(data, {'items', 'limit', 'has_more', 'next_cursor'});
    final raw = data['items'],
        more = data['has_more'],
        next = data['next_cursor'];
    if (data['limit'] != call.limit ||
        raw is! List ||
        raw.length > call.limit ||
        more is! bool ||
        more != (next != null) ||
        (more && raw.length != call.limit) ||
        (next != null &&
            (next is! String || !_validCursor(next) || next == call.cursor))) {
      _malformed();
    }
    final items = <ScheduleReadItem>[], ids = <String>{};
    DateTime? previous;
    for (final value in raw) {
      final item = _item(_object(value), call);
      final due = ((item.start ?? item.trigger) as ScheduleReadInstant).instant;
      if (!ids.add(item.id) || (previous != null && due.isBefore(previous))) {
        _malformed();
      }
      previous = due;
      items.add(item);
    }
    return ScheduleCalendarPage(items: items, nextCursor: next as String?);
  }

  ScheduleReadItem _item(Map<String, dynamic> data, ScheduleFixtureCall call) {
    _keys(data, {
      'id',
      'ref',
      'kind',
      'title',
      'state',
      'scheduled_at',
      'reminder_at',
      'reminder_state',
      'zone',
      'deadline_date',
      'recurrence',
      'end_at',
      'origin',
    });
    final id = data['id'], title = data['title'];
    final kind = switch (data['kind']) {
      'reminder' => ScheduleKind.reminder,
      'event' => ScheduleKind.event,
      _ => _malformed(),
    };
    if (id is! int ||
        id < 1 ||
        data['ref'] != 'R$id' ||
        title is! String ||
        title.trim().isEmpty ||
        data['zone'] != 'UTC+03:00' ||
        data['deadline_date'] != null ||
        data['recurrence'] != null ||
        data['end_at'] != null ||
        (call.collection != ScheduleFixtureCollection.calendar &&
            call.collection != _collection(kind))) {
      _malformed();
    }
    final status = switch (data['state']) {
      'pending' => ScheduleReadStatus.pending,
      'delivered' => ScheduleReadStatus.delivered,
      'cancelled' => ScheduleReadStatus.cancelled,
      'planned' => ScheduleReadStatus.planned,
      _ => _malformed(),
    };
    final reminderState = switch (data['reminder_state']) {
      'pending' => ScheduleReminderState.pending,
      'delivered' => ScheduleReminderState.delivered,
      'cancelled' => ScheduleReminderState.cancelled,
      'none' => ScheduleReminderState.none,
      'unknown' => ScheduleReminderState.unknown,
      _ => _malformed(),
    };
    final origin = switch (data['origin']) {
      'owner_turn' => ScheduleReadOrigin.ownerTurn,
      'owner_proposal' => ScheduleReadOrigin.ownerProposal,
      _ => _malformed(),
    };
    final start = _instant(data['scheduled_at']),
        trigger = _instant(data['reminder_at']);
    if (call.state != null && status != call.state) _malformed();
    if (kind == ScheduleKind.reminder) {
      if (start != null ||
          trigger == null ||
          status == ScheduleReadStatus.planned ||
          reminderState.name != status.name) {
        _malformed();
      }
    } else {
      if (start == null) _malformed();
      if (status == ScheduleReadStatus.planned) {
        if (trigger != null || reminderState != ScheduleReminderState.none) {
          _malformed();
        }
      } else if (status == ScheduleReadStatus.cancelled) {
        if (trigger != null || reminderState != ScheduleReminderState.unknown) {
          _malformed();
        }
      } else if (trigger == null ||
          start.instant != trigger.instant ||
          reminderState.name != status.name) {
        _malformed();
      }
    }
    final due = (start ?? trigger)!.instant;
    if (call.fromDay != null) {
      final from = _day(call.fromDay!).subtract(const Duration(hours: 3)),
          until = _day(call.untilDay!).subtract(const Duration(hours: 3));
      if (due.isBefore(from) || !due.isBefore(until)) _malformed();
    }
    return ScheduleReadItem(
      scope: call.scope,
      kind: kind,
      id: '$id',
      title: title,
      start: start,
      trigger: trigger,
      status: status,
      reminderState: reminderState,
      origin: origin,
    );
  }
}

Never _malformed() =>
    throw const ScheduleReadFailure(ScheduleReadFailureKind.malformed);
Map<String, dynamic> _object(Object? value) {
  if (value is! Map<String, dynamic>) _malformed();
  return value;
}

void _keys(Map<String, dynamic> data, Set<String> keys) {
  if (data.length != keys.length || !data.keys.every(keys.contains)) {
    _malformed();
  }
}

bool _validCursor(String value) {
  if (!RegExp(r'^[A-Za-z0-9_-]{22}$').hasMatch(value)) return false;
  try {
    final bytes = base64Url.decode('$value==');
    return bytes.length == 16 &&
        base64Url.encode(bytes).replaceAll('=', '') == value;
  } catch (_) {
    return false;
  }
}

DateTime _day(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) _malformed();
  final dt = DateTime.tryParse('${value}T00:00:00Z');
  if (dt == null ||
      dt.year < 1 ||
      dt.toIso8601String().substring(0, 10) != value) {
    _malformed();
  }
  return dt;
}

ScheduleReadInstant? _instant(Object? value) {
  if (value == null) return null;
  if (value is! String ||
      !RegExp(
        r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{6}\+00:00$',
      ).hasMatch(value)) {
    _malformed();
  }
  final dt = DateTime.tryParse(value);
  if (dt == null || !dt.isUtc || dt.year < 1) _malformed();
  final canonical =
      '${dt.toIso8601String().substring(0, 23)}${dt.microsecond.toString().padLeft(3, '0')}+00:00';
  if (canonical != value) _malformed();
  return ScheduleReadInstant(instant: dt, sourceText: value, zone: 'UTC+03:00');
}
