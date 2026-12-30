import 'dart:async';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/schedule/domain/schedule.dart';
import 'package:familiar/features/schedule/domain/schedule_read.dart';
import 'package:familiar/features/schedule/presentation/schedule_read_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReadRepository implements ScheduleReadRepository {
  static const scope = ScheduleReadScope.personal();
  final _invalidations = StreamController<ScheduleReadScope>.broadcast(
    sync: true,
  );
  Object? stamp = Object();
  @override
  Object? scopeStamp(ScheduleReadScope value) => value == scope ? stamp : null;
  @override
  Stream<ScheduleReadScope> get invalidatedScopes => _invalidations.stream;
  @override
  Future<ScheduleReadPage> load(
    ScheduleReadScope scope,
    ScheduleKind kind, {
    String? cursor,
    required int limit,
  }) async => ScheduleReadPage(
    scope: scope,
    kind: kind,
    cursor: cursor,
    limit: limit,
    items: [
      if (kind == ScheduleKind.reminder)
        ScheduleReadItem(
          scope: scope,
          kind: kind,
          id: 'r1',
          title: 'Fixture reminder',
          trigger: ScheduleReadInstant(
            instant: DateTime.utc(2026, 12, 30, 7),
            sourceText: '2026-12-30T10:00:00+03:00',
            zone: 'Europe/Moscow',
          ),
          status: ScheduleReadStatus.pending,
          reminderState: ScheduleReminderState.pending,
        ),
      if (kind == ScheduleKind.event)
        ScheduleReadItem(
          scope: scope,
          kind: kind,
          id: 'e1',
          title: 'Fixture event',
          start: const ScheduleReadDate('2026-12-31'),
        ),
    ],
  );
  void revoke() {
    stamp = null;
    _invalidations.add(scope);
  }

  Future<void> close() => _invalidations.close();
}

Finder key(String name) => find.byKey(Key(name));
Future<void> tap(WidgetTester tester, String name) async {
  await tester.ensureVisible(key(name));
  await tester.pumpAndSettle();
  await tester.tap(key(name));
  await tester.pumpAndSettle();
}

void main() {
  for (final size in [const Size(320, 640), const Size(820, 920)]) {
    testWidgets(
      'fixture-only profile schedule route, exact time roles, revoke clears ${size.width}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = _ReadRepository();
        final bloc = ScheduleReadBloc(repo, _ReadRepository.scope);
        addTearDown(repo.close);
        addTearDown(bloc.close);
        await tester.pumpWidget(
          BlocProvider.value(
            value: bloc,
            child: FamiliarApp(repository: DemoChatRepository()),
          ),
        );
        await tester.pumpAndSettle();
        await tap(tester, 'authDemoEntry');
        await tap(tester, 'authSkipDemoPin');
        await tap(tester, 'nav:profile');
        await tap(tester, 'profileSchedule');
        expect(key('scheduleReadLabel'), findsOneWidget);
        expect(key('scheduleCreate'), findsNothing);
        expect(find.text('Fixture reminder'), findsOneWidget);
        expect(
          find.textContaining('2026-12-30T10:00:00+03:00'),
          findsOneWidget,
        );
        expect(find.textContaining('Europe/Moscow'), findsOneWidget);
        await tester.ensureVisible(key('scheduleReadRow:event:e1'));
        await tester.pumpAndSettle();
        expect(find.textContaining('2026-12-31 (date only)'), findsOneWidget);
        expect(find.textContaining('00:00:00Z'), findsNothing);
        expect(tester.takeException(), isNull);
        repo.revoke();
        await tester.pumpAndSettle();
        expect(key('scheduleReadRevoked'), findsOneWidget);
        expect(find.text('Fixture event'), findsNothing);
        expect(find.text('Fixture reminder'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
  testWidgets(
    'background lock clears read snapshot and new app session cannot reuse fixture provider',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _ReadRepository();
      final bloc = ScheduleReadBloc(repo, _ReadRepository.scope);
      addTearDown(repo.close);
      addTearDown(bloc.close);
      await tester.pumpWidget(
        BlocProvider.value(
          value: bloc,
          child: FamiliarApp(repository: DemoChatRepository()),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'authDemoEntry');
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileSchedule');
      expect(find.text('Fixture reminder'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(find.text('Fixture reminder'), findsNothing);
      expect(bloc.state.collections, isEmpty);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileSchedule');
      expect(find.text('Fixture reminder'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileSchedule');
      expect(key('scheduleReadRevoked'), findsOneWidget);
      expect(find.text('Fixture reminder'), findsNothing);
      await tap(tester, 'scheduleReadRefresh');
      expect(key('scheduleReadRevoked'), findsOneWidget);
      expect(find.text('Fixture reminder'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
