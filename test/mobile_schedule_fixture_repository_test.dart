import 'dart:async';
import 'dart:convert';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/schedule/data/mobile_schedule_fixture_repository.dart';
import 'package:familiar/features/schedule/domain/schedule.dart';
import 'package:familiar/features/schedule/domain/schedule_read.dart';
import 'package:flutter_test/flutter_test.dart';

const personal = ScheduleReadScope.personal();
const time = '2026-12-30T21:00:00.123456+00:00';
final cursor = base64Url
    .encode(List.generate(16, (i) => i))
    .replaceAll('=', '');
Map<String, dynamic> row({
  int id = 1,
  String kind = 'reminder',
  String status = 'pending',
  Map<String, dynamic> overrides = const {},
}) => {
  'id': id,
  'ref': 'R$id',
  'kind': kind,
  'title': 'Fixture title',
  'state': status,
  'scheduled_at': kind == 'event' ? time : null,
  'reminder_at':
      kind == 'reminder' || status == 'pending' || status == 'delivered'
      ? time
      : null,
  'reminder_state': kind == 'event' && status == 'planned'
      ? 'none'
      : kind == 'event' && status == 'cancelled'
      ? 'unknown'
      : status,
  'zone': 'UTC+03:00',
  'deadline_date': null,
  'recurrence': null,
  'end_at': null,
  'origin': 'owner_turn',
  ...overrides,
};
Map<String, dynamic> page(
  List<Map<String, dynamic>> rows, {
  int limit = 20,
  String? next,
}) => {
  'items': rows,
  'limit': limit,
  'has_more': next != null,
  'next_cursor': next,
};
Matcher failure(ScheduleReadFailureKind kind) =>
    isA<ScheduleReadFailure>().having((e) => e.kind, 'kind', kind);
ScheduleFixtureGrant grant() => ScheduleFixtureGrant.fromFixtureMetadata({
  'scope': 'personal',
  'read': true,
  'provider_sync_supported': false,
  'project_supported': false,
});

class Fixture {
  Fixture() {
    repo = MobileScheduleFixtureRepository(
      grant: grant(),
      wire: (call) {
        calls.add(call);
        return responder(call);
      },
      sessionCurrent: () => current,
      sessionInvalidations: invalidations.stream,
    );
  }
  bool current = true;
  final calls = <ScheduleFixtureCall>[];
  final invalidations = StreamController<void>.broadcast(sync: true);
  late final MobileScheduleFixtureRepository repo;
  late Future<Map<String, dynamic>> Function(ScheduleFixtureCall) responder;
  Future<void> close() async {
    await repo.dispose();
    await invalidations.close();
  }
}

void main() {
  late Fixture f;
  setUp(() => f = Fixture());
  tearDown(() => f.close());
  test(
    'closed personal grant, route, statuses, cursor and date pair',
    () async {
      expect(
        () => ScheduleFixtureGrant.fromFixtureMetadata({
          'scope': 'personal',
          'read': true,
        }),
        throwsA(failure(ScheduleReadFailureKind.invalidScope)),
      );
      expect(
        () => ScheduleFixtureCall(
          scope: const ScheduleReadScope.project(1),
          collection: ScheduleFixtureCollection.events,
        ),
        throwsA(failure(ScheduleReadFailureKind.invalidScope)),
      );
      expect(
        () => ScheduleFixtureCall(
          scope: personal,
          collection: ScheduleFixtureCollection.reminders,
          state: ScheduleReadStatus.planned,
        ),
        throwsA(failure(ScheduleReadFailureKind.malformed)),
      );
      for (final value in ['../bad', 'AAAAAAAAAAAAAAAAAAAAAB', 'bad']) {
        expect(
          () => ScheduleFixtureCall(
            scope: personal,
            collection: ScheduleFixtureCollection.events,
            cursor: value,
          ),
          throwsA(failure(ScheduleReadFailureKind.malformed)),
        );
      }
      expect(
        () => ScheduleFixtureCall(
          scope: personal,
          collection: ScheduleFixtureCollection.events,
          fromDay: '2026-02-30',
          untilDay: '2026-03-01',
        ),
        throwsA(failure(ScheduleReadFailureKind.malformed)),
      );
      final call = ScheduleFixtureCall(
        scope: personal,
        collection: ScheduleFixtureCollection.events,
        fromDay: '2026-12-31',
        untilDay: '2027-01-01',
        state: ScheduleReadStatus.planned,
        cursor: cursor,
        limit: 1,
      );
      expect(call.path, ['schedule', 'personal', 'events']);
      expect(call.params, {
        'state': 'planned',
        'limit': '1',
        'cursor': cursor,
        'from_day': '2026-12-31',
        'until_day': '2027-01-01',
      });
    },
  );
  test(
    'triggers and event start are separate, explicit status and zone, no inferred end/deadline/recurrence',
    () async {
      f.responder = (c) async => page(
        c.collection == ScheduleFixtureCollection.reminders
            ? [row()]
            : [
                row(id: 2, kind: 'event', status: 'planned'),
                row(id: 3, kind: 'event', status: 'pending'),
                row(id: 4, kind: 'event', status: 'cancelled'),
              ],
      );
      final reminder = (await f.repo.load(
        personal,
        ScheduleKind.reminder,
        limit: 20,
      )).items.single;
      expect(reminder.start, isNull);
      final instant = reminder.trigger as ScheduleReadInstant;
      expect(instant.instant, DateTime.utc(2026, 12, 30, 21, 0, 0, 123, 456));
      expect(instant.zone, 'UTC+03:00');
      final events = (await f.repo.load(
        personal,
        ScheduleKind.event,
        limit: 20,
      )).items;
      expect(events[0].trigger, isNull);
      expect(events[0].reminderState, ScheduleReminderState.none);
      expect(
        (events[1].start as ScheduleReadInstant).instant,
        (events[1].trigger as ScheduleReadInstant).instant,
      );
      expect(events[2].reminderState, ScheduleReminderState.unknown);
      expect(events[2].trigger, isNull);
      for (final item in [reminder, ...events]) {
        expect(item.end, isNull);
        expect(item.deadline, isNull);
        expect(item.recurrence, isNull);
        expect(item.origin, ScheduleReadOrigin.ownerTurn);
      }
    },
  );
  test(
    'exact date filter in source zone, pagination and local combined calendar',
    () async {
      f.responder = (call) async =>
          page([row()], limit: 1, next: call.cursor == null ? cursor : null);
      final first = await f.repo.load(
        personal,
        ScheduleKind.reminder,
        limit: 1,
        fromDay: '2026-12-31',
        untilDay: '2027-01-01',
      );
      expect(first.nextCursor, cursor);
      final second = await f.repo.load(
        personal,
        ScheduleKind.reminder,
        limit: 1,
        cursor: cursor,
      );
      expect(second.nextCursor, isNull);
      await expectLater(
        f.repo.load(
          personal,
          ScheduleKind.reminder,
          limit: 1,
          fromDay: '2026-12-30',
          untilDay: '2026-12-31',
        ),
        throwsA(failure(ScheduleReadFailureKind.malformed)),
      );
      f.responder = (call) async => page([row(), row(id: 2, kind: 'event')]);
      final combined = await f.repo.calendar(personal, limit: 20);
      expect(combined.items.map((e) => e.kind), [
        ScheduleKind.reminder,
        ScheduleKind.event,
      ]);
      expect(f.calls.last.path, ['schedule', 'personal', 'calendar']);
    },
  );
  test(
    'reject malformed or fabricated fields, wrong kind/id, duplicate and out of order',
    () async {
      for (final bad in [
        row(overrides: {'deadline_date': '2026-12-31'}),
        row(overrides: {'zone': 'Europe/Moscow'}),
        row(overrides: {'reminder_at': '2026-02-30T21:00:00.000000+00:00'}),
        row(overrides: {'reminder_state': 'none'}),
        row(overrides: {'origin': 'guessed'}),
        row(kind: 'event'),
        row(overrides: {'provider_synced': true}),
      ]) {
        f.responder = (_) async => page([bad]);
        await expectLater(
          f.repo.load(personal, ScheduleKind.reminder, limit: 20),
          throwsA(failure(ScheduleReadFailureKind.malformed)),
        );
      }
      f.responder = (_) async => page([row(), row()]);
      await expectLater(
        f.repo.load(personal, ScheduleKind.reminder, limit: 20),
        throwsA(failure(ScheduleReadFailureKind.malformed)),
      );
      f.responder = (_) async => row(id: 2);
      await expectLater(
        f.repo.detail(personal, ScheduleKind.reminder, 1),
        throwsA(failure(ScheduleReadFailureKind.malformed)),
      );
    },
  );
  test(
    'detail absent distinguished from grant revocation and no project transport',
    () async {
      f.responder = (call) async {
        if (call.id != null) {
          throw const PairingFailure(PairingFailureKind.notFound);
        }
        return page([], limit: 1);
      };
      await expectLater(
        f.repo.detail(personal, ScheduleKind.reminder, 9),
        throwsA(failure(ScheduleReadFailureKind.notFound)),
      );
      expect(f.repo.scopeStamp(personal), isNotNull);
      await expectLater(
        f.repo.load(
          const ScheduleReadScope.project(1),
          ScheduleKind.reminder,
          limit: 20,
        ),
        throwsA(failure(ScheduleReadFailureKind.invalidScope)),
      );
      expect(f.calls.length, 2);
      f.responder = (_) async =>
          throw const PairingFailure(PairingFailureKind.notFound);
      await expectLater(
        f.repo.load(personal, ScheduleKind.event, limit: 20),
        throwsA(failure(ScheduleReadFailureKind.revoked)),
      );
      expect(f.repo.scopeStamp(personal), isNull);
    },
  );
  test(
    'session invalidation rejects pending successful response, typed failures never retry automatically',
    () async {
      f.responder = (_) async =>
          throw const PairingFailure(PairingFailureKind.timeout);
      await expectLater(
        f.repo.load(personal, ScheduleKind.event, limit: 20),
        throwsA(failure(ScheduleReadFailureKind.timeout)),
      );
      expect(f.calls.length, 1);
      final pending = Completer<Map<String, dynamic>>();
      f.responder = (_) => pending.future;
      final waiting = f.repo.load(personal, ScheduleKind.reminder, limit: 20);
      f.current = false;
      f.invalidations.add(null);
      pending.complete(page([row()]));
      await expectLater(
        waiting,
        throwsA(failure(ScheduleReadFailureKind.revoked)),
      );
      expect(f.repo.scopeStamp(personal), isNull);
    },
  );
}
