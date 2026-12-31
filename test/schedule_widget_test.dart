import 'package:familiar/shared/presentation/familiar_fields.dart';
import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/schedule/data/demo_schedule_repository.dart';
import 'package:familiar/features/schedule/domain/schedule.dart';
import 'package:familiar/features/schedule/presentation/schedule_bloc.dart';
import 'package:familiar/features/schedule/presentation/schedule_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

Finder key(String name) => find.byKey(Key(name));
Future<void> tap(WidgetTester tester, String name) async {
  await tester.ensureVisible(key(name));
  await tester.pumpAndSettle();
  await tester.tap(key(name));
  await tester.pumpAndSettle();
}

void size(WidgetTester tester, Size value) {
  tester.view.physicalSize = value;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> demo(WidgetTester tester, {bool pin = false}) async {
  await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
  await tester.pumpAndSettle();
  await tap(tester, 'authDemoEntry');
  if (pin) {
    await tester.enterText(key('authPin'), '123456');
    await tap(tester, 'authPinSubmit');
    await tester.enterText(key('authPin'), '123456');
    await tap(tester, 'authPinSubmit');
  } else {
    await tap(tester, 'authSkipDemoPin');
  }
  await tap(tester, 'nav:profile');
  await tap(tester, 'profileSchedule');
}

Future<ScheduleBloc> list(WidgetTester tester, {bool dark = false}) async {
  final now = DateTime(2026, 12, 30, 12);
  final bloc = ScheduleBloc(
    DemoScheduleRepository(now: () => now),
    now: () => now,
  )..add(const ScheduleStarted());
  addTearDown(bloc.close);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      home: BlocProvider.value(value: bloc, child: const ScheduleScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return bloc;
}

void main() {
  testWidgets(
    '320px narrow list distinguishes types and date filters; calendar disabled',
    (tester) async {
      size(tester, const Size(320, 640));
      final bloc = await list(tester);
      expect(find.text('Reminders and events'), findsOneWidget);
      expect(
        tester
            .widget<FamiliarIconButton>(key('scheduleCalendarDisabled'))
            .onPressed,
        isNull,
      );
      expect(key('scheduleItem:demo-reminder-overdue'), findsOneWidget);
      await tap(tester, 'scheduleKindFilter:event');
      expect(key('scheduleItem:demo-reminder-overdue'), findsNothing);
      expect(key('scheduleItem:demo-event-upcoming'), findsOneWidget);
      await tap(tester, 'scheduleDateFilter');
      await tester.tap(find.text('Today').last);
      await tester.pumpAndSettle();
      expect(key('scheduleItem:demo-event-upcoming'), findsNothing);
      expect(bloc.state.date, ScheduleDateFilter.today);
      await tap(tester, 'scheduleGroup:upcoming');
      expect(bloc.state.collapsed, contains(ScheduleGroup.upcoming));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dark tablet short upcoming cards use two columns', (
    tester,
  ) async {
    size(tester, const Size(820, 900));
    await list(tester, dark: true);
    final first = key('scheduleItem:demo-reminder-upcoming'),
        second = key('scheduleItem:demo-event-reminder');
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
    expect(tester.getTopLeft(first).dx, lessThan(tester.getTopLeft(second).dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'real entry local create reminder, repeat rule, edit, postpone, dismiss/reopen/complete',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester);
      await tap(tester, 'scheduleCreate');
      await tap(tester, 'scheduleSave');
      expect(find.text('Enter a title'), findsOneWidget);
      await tester.enterText(key('scheduleTitle'), 'Local synthetic reminder');
      await tester.enterText(key('scheduleNotes'), 'Local note');
      await tap(tester, 'scheduleRecurrence');
      await tester.tap(find.text('Daily').last);
      await tester.pumpAndSettle();
      await tap(tester, 'scheduleSave');
      await tap(tester, 'scheduleDetail:local-schedule-1');
      expect(find.text('Local note'), findsOneWidget);
      expect(find.text('Daily · rule only'), findsOneWidget);
      await tap(tester, 'scheduleEdit');
      expect(
        tester.widget<FamiliarFormField>(key('scheduleTitle')).controller!.text,
        'Local synthetic reminder',
      );
      await tester.enterText(key('scheduleTitle'), 'Edited reminder');
      await tap(tester, 'scheduleSave');
      expect(find.text('Edited reminder'), findsOneWidget);
      await tap(tester, 'schedulePostpone');
      await tap(tester, 'scheduleDismiss');
      expect(find.text('Reminder · Dismissed'), findsOneWidget);
      await tap(tester, 'scheduleReopen');
      await tap(tester, 'scheduleComplete');
      expect(find.text('Reminder · Completed'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'profileSchedule');
      expect(find.text('Edited reminder'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'event optional reminder association and separate detail in actual profile entry',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester);
      await tap(tester, 'scheduleCreate');
      await tap(tester, 'scheduleKind');
      await tester.tap(find.text('Event').last);
      await tester.pumpAndSettle();
      await tester.enterText(key('scheduleTitle'), 'Local event');
      await tap(tester, 'scheduleEventReminder');
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tap(tester, 'scheduleSave');
      await tap(tester, 'scheduleDetail:local-schedule-1');
      expect(find.textContaining('Linked reminder: Active'), findsOneWidget);
      await tap(tester, 'scheduleLinked');
      await tap(tester, 'scheduleDismiss');
      expect(find.text('Reminder · Dismissed'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.textContaining('Linked reminder: Dismissed'), findsOneWidget);
      expect(find.text('Event · Active'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'background lock closes schedule editor/date modal, preserves session and sign-out clears',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester, pin: true);
      await tap(tester, 'scheduleCreate');
      await tester.enterText(key('scheduleTitle'), 'Session reminder');
      await tap(tester, 'scheduleSave');
      await tap(tester, 'scheduleDetail:local-schedule-1');
      await tap(tester, 'scheduleEdit');
      await tester.enterText(key('scheduleTitle'), 'Unsaved schedule text');
      await tap(tester, 'scheduleStart');
      expect(find.byType(DatePickerDialog), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(key('scheduleTitle'), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileSchedule');
      expect(find.text('Session reminder'), findsOneWidget);
      expect(find.text('Unsaved schedule text'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileSchedule');
      expect(find.text('Session reminder'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
