import 'package:familiar/features/schedule/data/demo_schedule_repository.dart';
import 'package:familiar/features/schedule/domain/schedule.dart';
import 'package:familiar/features/schedule/presentation/schedule_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime(2026, 12, 30, 12);
Future<void> send(ScheduleBloc bloc, ScheduleEvent event) async {
  bloc.add(event);
  await Future<void>.delayed(Duration.zero);
}

class _Duplicates extends DemoScheduleRepository {
  @override
  List<ScheduleItem> load() => [...super.load(), super.load().first];
}

class _InvalidLinks extends DemoScheduleRepository {
  @override
  List<ScheduleItem> load() => [
    ScheduleItem(
      id: 'orphan',
      kind: ScheduleKind.reminder,
      title: 'Orphan',
      startsAt: now,
      status: ScheduleStatus.active,
      recurrence: ScheduleRecurrence.none,
      linkedEventId: 'absent',
    ),
  ];
}

void main() {
  test('overdue notification differs from elapsed or ongoing event', () {
    final repo = DemoScheduleRepository(now: () => now);
    expect(scheduleGroup(repo.load().first, now), ScheduleGroup.overdue);
    final past = repo.create(
      ScheduleDraft(
        kind: ScheduleKind.event,
        title: 'Past',
        startsAt: now.subtract(const Duration(hours: 1)),
      ),
    );
    expect(scheduleGroup(past, now), ScheduleGroup.recent);
    final current = repo.create(
      ScheduleDraft(
        kind: ScheduleKind.event,
        title: 'Current',
        startsAt: now.subtract(const Duration(hours: 1)),
        endsAt: now.add(const Duration(hours: 1)),
      ),
    );
    expect(scheduleGroup(current, now), ScheduleGroup.upcoming);
    expect(scheduleMatchesDate(current, ScheduleDateFilter.today, now), isTrue);
    expect(scheduleMatchesDate(current, ScheduleDateFilter.past, now), isFalse);
    final exact = repo.create(
      ScheduleDraft(kind: ScheduleKind.reminder, title: 'Now', startsAt: now),
    );
    expect(scheduleGroup(exact, now), ScheduleGroup.upcoming);
  });

  test(
    'draft validates date-kind separation, local time, end and reminder ordering',
    () {
      ScheduleDraft draft({
        ScheduleKind kind = ScheduleKind.event,
        DateTime? start,
        DateTime? end,
        DateTime? reminder,
        String title = 'Test',
      }) => ScheduleDraft(
        kind: kind,
        title: title,
        startsAt: start ?? now,
        endsAt: end,
        eventReminderAt: reminder,
      );
      expect(draft(end: now).valid, isTrue);
      expect(
        draft(end: now.subtract(const Duration(seconds: 1))).valid,
        isFalse,
      );
      expect(draft(reminder: now).valid, isTrue);
      expect(
        draft(reminder: now.add(const Duration(seconds: 1))).valid,
        isFalse,
      );
      expect(draft(kind: ScheduleKind.reminder, end: now).valid, isFalse);
      expect(draft(kind: ScheduleKind.reminder, reminder: now).valid, isFalse);
      expect(draft(start: now.toUtc()).valid, isFalse);
      expect(draft(title: '  ').valid, isFalse);
    },
  );

  test(
    'create event reminder atomically, maintain stable reciprocal IDs and independent status',
    () {
      final repo = DemoScheduleRepository(now: () => now);
      final start = now.add(const Duration(hours: 2));
      final event = repo.create(
        ScheduleDraft(
          kind: ScheduleKind.event,
          title: 'A meeting',
          startsAt: start,
          endsAt: start.add(const Duration(hours: 1)),
          eventReminderAt: now.add(const Duration(hours: 1)),
          recurrence: ScheduleRecurrence.weekly,
        ),
      );
      final id = event.linkedReminderId!;
      final linked = repo.load().singleWhere((item) => item.id == id);
      expect(linked.kind, ScheduleKind.reminder);
      expect(linked.linkedEventId, event.id);
      expect(linked.recurrence, ScheduleRecurrence.none);
      repo.setStatus(linked.id, ScheduleStatus.dismissed);
      final edited = repo.edit(
        event.id,
        ScheduleDraft(
          kind: ScheduleKind.event,
          title: 'Edited meeting',
          startsAt: start,
          endsAt: start,
          eventReminderAt: now.add(const Duration(minutes: 45)),
        ),
      );
      expect(edited.id, event.id);
      expect(edited.linkedReminderId, id);
      final updated = repo.load().singleWhere((item) => item.id == id);
      expect(updated.title, 'Edited meeting');
      expect(updated.status, ScheduleStatus.dismissed);
      expect(edited.status, ScheduleStatus.active);
      repo.edit(
        event.id,
        ScheduleDraft(
          kind: ScheduleKind.event,
          title: 'Edited meeting',
          startsAt: start,
        ),
      );
      expect(repo.load().any((item) => item.id == id), isFalse);
      expect(
        repo.load().singleWhere((item) => item.id == event.id).linkedReminderId,
        isNull,
      );
      expect(
        repo.load().map((item) => item.id).toSet().length,
        repo.load().length,
      );
    },
  );

  test(
    'postpone only active future reminder and linked date cannot exceed event',
    () {
      final repo = DemoScheduleRepository(now: () => now);
      final item = repo.load().first;
      expect(
        () => repo.postpone(item.id, now.subtract(const Duration(minutes: 5))),
        throwsA(isA<ScheduleException>()),
      );
      final later = now.add(const Duration(hours: 1));
      expect(repo.postpone(item.id, later).startsAt, later);
      repo.setStatus(item.id, ScheduleStatus.completed);
      expect(
        () => repo.postpone(item.id, later.add(const Duration(hours: 1))),
        throwsA(isA<ScheduleException>()),
      );
      final event = repo.load().singleWhere(
        (item) =>
            item.kind == ScheduleKind.event && item.linkedReminderId != null,
      );
      expect(
        () => repo.postpone(
          event.id,
          event.startsAt.add(const Duration(hours: 1)),
        ),
        throwsA(isA<ScheduleException>()),
      );
      expect(
        () => repo.postpone(
          event.linkedReminderId!,
          event.startsAt.add(const Duration(minutes: 1)),
        ),
        throwsA(isA<ScheduleException>()),
      );
      expect(
        () => repo.edit(
          event.linkedReminderId!,
          ScheduleDraft(
            kind: ScheduleKind.reminder,
            title: 'Wrong',
            startsAt: event.startsAt,
            recurrence: ScheduleRecurrence.daily,
          ),
        ),
        throwsA(isA<ScheduleException>()),
      );
      expect(
        repo.postpone(event.linkedReminderId!, event.startsAt).startsAt,
        event.startsAt,
      );
    },
  );

  test(
    'cap prevents partial event+reminder and new session resets locally',
    () {
      final repo = DemoScheduleRepository(now: () => now);
      for (
        var i = repo.load().length;
        i < DemoScheduleRepository.maxItems - 1;
        i++
      ) {
        repo.create(
          ScheduleDraft(
            kind: ScheduleKind.reminder,
            title: 'Sample',
            startsAt: now,
          ),
        );
      }
      final before = repo.load().length;
      expect(
        () => repo.create(
          ScheduleDraft(
            kind: ScheduleKind.event,
            title: 'No room for two',
            startsAt: now,
            eventReminderAt: now,
          ),
        ),
        throwsA(isA<ScheduleException>()),
      );
      expect(repo.load().length, before);
      expect(DemoScheduleRepository(now: () => now).load().length, 5);
    },
  );

  test(
    'date filters handle inclusive today/7-day range and multi-day period',
    () {
      final repo = DemoScheduleRepository(now: () => now);
      final today = repo.create(
        ScheduleDraft(
          kind: ScheduleKind.reminder,
          title: 'Today',
          startsAt: DateTime(now.year, now.month, now.day, 23, 59),
        ),
      );
      final eighth = repo.create(
        ScheduleDraft(
          kind: ScheduleKind.reminder,
          title: 'Outside',
          startsAt: DateTime(now.year, now.month, now.day + 7),
        ),
      );
      final span = repo.create(
        ScheduleDraft(
          kind: ScheduleKind.event,
          title: 'Spans today',
          startsAt: DateTime(now.year, now.month, now.day - 1),
          endsAt: DateTime(now.year, now.month, now.day + 1),
        ),
      );
      expect(scheduleMatchesDate(today, ScheduleDateFilter.today, now), isTrue);
      expect(
        scheduleMatchesDate(eighth, ScheduleDateFilter.nextSevenDays, now),
        isFalse,
      );
      expect(scheduleMatchesDate(span, ScheduleDateFilter.today, now), isTrue);
    },
  );

  test(
    'BLoC filter groups, stable chronological order, mutations and refresh',
    () async {
      var clock = now;
      final bloc = ScheduleBloc(
        DemoScheduleRepository(now: () => clock),
        now: () => clock,
      );
      addTearDown(bloc.close);
      await send(bloc, const ScheduleStarted());
      expect(
        bloc.state.group(ScheduleGroup.overdue).single.id,
        'demo-reminder-overdue',
      );
      expect(bloc.state.group(ScheduleGroup.upcoming).map((item) => item.id), [
        'demo-reminder-upcoming',
        'demo-event-reminder',
        'demo-event-upcoming',
      ]);
      await send(bloc, const ScheduleKindChanged(ScheduleKind.event));
      expect(bloc.state.group(ScheduleGroup.overdue), isEmpty);
      expect(
        bloc.state.group(ScheduleGroup.upcoming).single.id,
        'demo-event-upcoming',
      );
      await send(bloc, const ScheduleKindChanged(null));
      await send(
        bloc,
        const ScheduleStatusFilterChanged(ScheduleStatus.completed),
      );
      expect(
        bloc.state.group(ScheduleGroup.recent).single.id,
        'demo-event-recent',
      );
      await send(bloc, const ScheduleStatusFilterChanged(null));
      await send(
        bloc,
        const ScheduleDateFilterChanged(ScheduleDateFilter.today),
      );
      expect(
        bloc.state.group(ScheduleGroup.upcoming).single.id,
        'demo-reminder-upcoming',
      );
      await send(bloc, const ScheduleDateFilterChanged(ScheduleDateFilter.all));
      await send(bloc, const ScheduleGroupToggled(ScheduleGroup.recent));
      expect(bloc.state.collapsed, contains(ScheduleGroup.recent));
      await send(
        bloc,
        SchedulePostponed(
          'demo-reminder-overdue',
          now.add(const Duration(hours: 1)),
        ),
      );
      expect(bloc.state.group(ScheduleGroup.overdue), isEmpty);
      await send(
        bloc,
        const ScheduleStatusChanged(
          'demo-reminder-overdue',
          ScheduleStatus.dismissed,
        ),
      );
      expect(
        bloc.state
            .group(ScheduleGroup.recent)
            .any((item) => item.id == 'demo-reminder-overdue'),
        isTrue,
      );
      await send(
        bloc,
        ScheduleCreated(
          ScheduleDraft(
            kind: ScheduleKind.reminder,
            title: 'New',
            startsAt: now,
          ),
        ),
      );
      final item = bloc.state.items.singleWhere((item) => item.title == 'New');
      await send(
        bloc,
        ScheduleEdited(
          item.id,
          ScheduleDraft(
            kind: ScheduleKind.reminder,
            title: 'Renamed',
            startsAt: now,
          ),
        ),
      );
      expect(bloc.state.find(item.id)!.title, 'Renamed');
      clock = now.add(const Duration(minutes: 1));
      await send(bloc, const ScheduleRefreshed());
      expect(
        bloc.state.group(ScheduleGroup.overdue).any((row) => row.id == item.id),
        isTrue,
      );
      await send(
        bloc,
        const ScheduleStatusChanged('foreign', ScheduleStatus.completed),
      );
      expect(bloc.state.failed, isTrue);
      expect(bloc.state.items, hasLength(6));
    },
  );

  test('duplicate repository output fails closed', () async {
    final bloc = ScheduleBloc(_Duplicates());
    addTearDown(bloc.close);
    await send(bloc, const ScheduleStarted());
    expect(bloc.state.failed, isTrue);
    expect(bloc.state.items, isEmpty);
  });
  test(
    'orphan association fails closed and cannot render invalid item',
    () async {
      final bloc = ScheduleBloc(_InvalidLinks());
      addTearDown(bloc.close);
      await send(bloc, const ScheduleStarted());
      expect(bloc.state.failed, isTrue);
      expect(bloc.state.items, isEmpty);
    },
  );

  test(
    'quick postpone uses current time, recurrence remains only a rule on refresh',
    () async {
      var clock = now;
      final repo = DemoScheduleRepository(now: () => clock);
      final bloc = ScheduleBloc(repo, now: () => clock);
      addTearDown(bloc.close);
      await send(bloc, const ScheduleStarted());
      final count = bloc.state.items.length;
      clock = now.add(const Duration(days: 8));
      await send(bloc, const SchedulePostponeHour('demo-reminder-upcoming'));
      expect(
        bloc.state.find('demo-reminder-upcoming')!.startsAt,
        clock.add(const Duration(hours: 1)),
      );
      expect(
        bloc.state.find('demo-reminder-upcoming')!.recurrence,
        ScheduleRecurrence.weekly,
      );
      await send(bloc, const ScheduleRefreshed());
      expect(bloc.state.items.length, count);
    },
  );
}
