import 'package:familiar/shared/presentation/familiar_progress.dart';
import 'package:familiar/shared/presentation/familiar_fields.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/organizer/data/demo_organizer_repository.dart';
import 'package:familiar/features/organizer/presentation/organizer_bloc.dart';
import 'package:familiar/features/organizer/presentation/organizer_screen.dart';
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
  await tap(tester, 'profileOrganizer');
}

Future<void> openDemoList(WidgetTester tester, {bool dark = false}) async {
  final bloc = OrganizerBloc(DemoOrganizerRepository())
    ..add(const OrganizerStarted());
  addTearDown(bloc.close);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      home: BlocProvider.value(value: bloc, child: const OrganizerScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'manual goal demands steps, renders progress and assignment remains separate',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester);
      await tap(tester, 'organizerCreate');
      await tap(tester, 'organizerKind');
      await tester.tap(find.text('Goal').last);
      await tester.pumpAndSettle();
      await tester.enterText(key('organizerTitle'), 'Local complex goal');
      await tap(tester, 'organizerSave');
      expect(find.text('A goal needs steps'), findsOneWidget);
      await tester.enterText(
        key('organizerStepsInput'),
        'First step\nSecond step',
      );
      await tap(tester, 'organizerSave');
      expect(key('organizerItem:local-demo-1'), findsOneWidget);
      await tap(tester, 'organizerDetail:local-demo-1');
      expect(
        tester
            .widget<FamiliarLinearProgress>(
              key('organizerProgress:local-demo-1'),
            )
            .value,
        0,
      );
      await tap(tester, 'organizerStep:local-demo-1:local-demo-2');
      expect(
        tester
            .widget<FamiliarLinearProgress>(
              key('organizerProgress:local-demo-1'),
            )
            .value,
        .5,
      );
      expect(find.text('In progress'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'organizerCreate');
      await tap(tester, 'organizerKind');
      await tester.tap(find.text('Assignment').last);
      await tester.pumpAndSettle();
      await tester.enterText(key('organizerTitle'), 'Local assignment');
      await tap(tester, 'organizerSave');
      expect(key('organizerItem:local-demo-4'), findsOneWidget);
      await tap(tester, 'organizerGroup:assignment');
      expect(key('organizerItem:local-demo-4'), findsNothing);
      expect(key('organizerItem:local-demo-1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('320px narrow list, steps and status filter; no overflow', (
    tester,
  ) async {
    size(tester, const Size(320, 640));
    await openDemoList(tester);
    expect(find.text('Goals, tasks and assignments'), findsOneWidget);
    expect(
      find.textContaining('Complex assignments with steps'),
      findsOneWidget,
    );
    await tap(tester, 'organizerSteps:demo-goal-1');
    await tap(tester, 'organizerStep:demo-goal-1:demo-step-2');
    expect(
      tester
          .widget<FamiliarLinearProgress>(key('organizerProgress:demo-goal-1'))
          .value,
      closeTo(2 / 3, .00001),
    );
    await tap(tester, 'organizerGroup:goal');
    expect(key('organizerItem:demo-goal-1'), findsNothing);
    await tap(tester, 'organizerFilter:done');
    expect(key('organizerItem:demo-task-1'), findsNothing);
    expect(key('organizerItem:demo-task-2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tablet dark uses two columns for short personal tasks', (
    tester,
  ) async {
    size(tester, const Size(820, 900));
    await openDemoList(tester, dark: true);
    final first = key('organizerItem:demo-task-1'),
        second = key('organizerItem:demo-task-2');
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
    expect(tester.getTopLeft(first).dx, lessThan(tester.getTopLeft(second).dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'real entry profile organizer create and edit local task, check done, notes/history',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester);
      await tap(tester, 'organizerCreate');
      await tap(tester, 'organizerSave');
      expect(find.text('Enter a title'), findsOneWidget);
      await tester.enterText(key('organizerTitle'), 'Synthetic local task');
      await tester.enterText(key('organizerNotes'), 'Synthetic note');
      await tap(tester, 'organizerSave');
      final tile = key('organizerItem:local-demo-1');
      expect(tile, findsOneWidget);
      await tap(tester, 'organizerDetail:local-demo-1');
      expect(find.text('Synthetic note'), findsOneWidget);
      expect(find.text('Local history'), findsOneWidget);
      await tap(tester, 'organizerEdit');
      expect(
        tester
            .widget<FamiliarFormField>(key('organizerTitle'))
            .controller!
            .text,
        'Synthetic local task',
      );
      await tester.enterText(key('organizerTitle'), 'Edited local task');
      await tap(tester, 'organizerSave');
      expect(find.text('Edited local task'), findsOneWidget);
      expect(find.textContaining('Edited locally'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'organizerCheck:local-demo-1');
      expect(
        find.descendant(of: tile, matching: find.text('Done')),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'profileOrganizer');
      expect(find.text('Edited local task'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PIN background lock closes organizer editor and retains session data; sign-out clears it',
    (tester) async {
      size(tester, const Size(390, 844));
      await demo(tester, pin: true);
      await tap(tester, 'organizerCreate');
      await tester.enterText(key('organizerTitle'), 'Session local task');
      await tap(tester, 'organizerSave');
      await tap(tester, 'organizerDetail:local-demo-1');
      await tap(tester, 'organizerEdit');
      await tester.enterText(key('organizerTitle'), 'Unsaved edit');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(key('organizerTitle'), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileOrganizer');
      expect(find.text('Session local task'), findsOneWidget);
      expect(find.text('Unsaved edit'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileOrganizer');
      expect(find.text('Session local task'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
