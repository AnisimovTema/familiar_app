import 'package:familiar/shared/presentation/familiar_editorial.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/project_organizer/presentation/project_organizer_read_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/project_organizer_fixture_rows.dart';
import 'workspace_widget_test.dart' show key, tap, size;

Future<void> enter(
  WidgetTester tester,
  ProjectOrganizerReadBloc bloc, {
  bool pin = false,
}) async {
  await tester.pumpWidget(
    RepositoryProvider.value(
      value: ProjectOrganizerFixtureAccess({'demo-project-library': bloc}),
      child: FamiliarApp(repository: DemoChatRepository()),
    ),
  );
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
}

Future<void> open(WidgetTester tester) async {
  await tap(tester, 'workspaceOpen');
  await tap(tester, 'workspaceProject:demo-project-library');
  await tap(tester, 'projectOpenOrganizer');
}

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Back').first);
  await tester.pumpAndSettle();
}

void main() {
  for (final s in [const Size(320, 640), const Size(820, 900)]) {
    testWidgets(
      'exact injected project route, assignments and parent steps, no edit controls $s',
      (tester) async {
        size(tester, s);
        final f = FixtureProjectWire(),
            bloc = ProjectOrganizerReadBloc(f.repository, scope);
        addTearDown(() async {
          await bloc.close();
          await f.close();
        });
        await enter(tester, bloc);
        await open(tester);
        expect(key('projectOrganizerReadLabel'), findsOneWidget);
        expect(find.text('Exact project #101'), findsOneWidget);
        expect(key('projectOrganizerReadOnly'), findsOneWidget);
        expect(find.text('Assistessa assignments'), findsOneWidget);
        expect(find.text('Your tasks'), findsOneWidget);
        expect(key('projectOrganizerRow:PG$goalId'), findsOneWidget);
        expect(key('projectOrganizerRow:PT$taskId'), findsOneWidget);
        expect(key('projectOrganizerRow:PT$secondTaskId'), findsOneWidget);
        expect(find.byType(Checkbox), findsNothing);
        await tap(tester, 'projectOrganizerRow:PG$goalId');
        expect(key('projectOrganizerChild:PT$taskId'), findsOneWidget);
        expect(key('projectOrganizerChild:PT$secondTaskId'), findsOneWidget);
        await tap(tester, 'projectOrganizerRow:PT$taskId');
        expect(key('projectOrganizerChild:PS$stepId'), findsOneWidget);
        expect(find.textContaining('inherited: Assistessa'), findsOneWidget);
        await tap(tester, 'projectOrganizerFilter:task:assistant');
        expect(key('projectOrganizerRow:PT$secondTaskId'), findsNothing);
        expect(key('projectOrganizerRow:PT$taskId'), findsOneWidget);
        expect(tester.takeException(), isNull);
        f.denied = true;
        await tap(tester, 'projectOrganizerRefresh');
        expect(key('projectOrganizerRevoked'), findsOneWidget);
        expect(key('projectOrganizerRow:PT$taskId'), findsNothing);
        expect(key('projectOrganizerChild:PT$taskId'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
  testWidgets(
    'mapping only exact project; default demo project has no organizer fixture tile',
    (tester) async {
      size(tester, const Size(390, 844));
      final f = FixtureProjectWire(),
          bloc = ProjectOrganizerReadBloc(f.repository, scope);
      addTearDown(() async {
        await bloc.close();
        await f.close();
      });
      await enter(tester, bloc);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-studio');
      expect(key('projectOpenOrganizer'), findsNothing);
      expect(f.calls, isEmpty);
      await back(tester);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-library');
      expect(key('projectOpenOrganizer'), findsOneWidget);
      expect(f.calls, isEmpty);
      await back(tester);
      await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
      await tester.pumpAndSettle();
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-library');
      expect(key('projectOpenOrganizer'), findsNothing);
      expect(f.calls, isEmpty);
    },
  );
  testWidgets(
    'PIN background clears nested project snapshot; same app session reopens; new session cannot reuse fixture',
    (tester) async {
      size(tester, const Size(390, 844));
      final f = FixtureProjectWire(),
          bloc = ProjectOrganizerReadBloc(f.repository, scope);
      addTearDown(() async {
        await bloc.close();
        await f.close();
      });
      await enter(tester, bloc, pin: true);
      await open(tester);
      await tap(tester, 'projectOrganizerRow:PG$goalId');
      expect(bloc.state.details.isNotEmpty, true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await open(tester);
      expect(key('projectOrganizerRow:PG$goalId'), findsOneWidget);
      await back(tester);
      expect(bloc.state.collections, isEmpty);
      await back(tester);
      await tap(tester, 'nav:profile');
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await open(tester);
      expect(key('projectOrganizerRevoked'), findsOneWidget);
      expect(key('projectOrganizerRow:PG$goalId'), findsNothing);
      final count = f.calls.length;
      await tap(tester, 'projectOrganizerRefresh');
      expect(f.calls.length, count);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'unopened injected project mapping cannot follow into a later app session',
    (tester) async {
      size(tester, const Size(390, 844));
      final f = FixtureProjectWire(),
          bloc = ProjectOrganizerReadBloc(f.repository, scope);
      addTearDown(() async {
        await bloc.close();
        await f.close();
      });
      await enter(tester, bloc);
      expect(f.calls, isEmpty);
      await tap(tester, 'nav:profile');
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await open(tester);
      expect(key('projectOrganizerRevoked'), findsOneWidget);
      expect(f.calls, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'Russian dark system theme with enlarged text retains exact shared gradient and read-only route',
    (tester) async {
      size(tester, const Size(320, 640));
      tester.binding.platformDispatcher.localesTestValue = const [Locale('ru')];
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      addTearDown(
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final f = FixtureProjectWire(),
          bloc = ProjectOrganizerReadBloc(f.repository, scope);
      addTearDown(() async {
        await bloc.close();
        await f.close();
      });
      await enter(tester, bloc);
      await open(tester);
      expect(find.text('Только проект №101'), findsOneWidget);
      expect(find.text('Поручения Ассистессе'), findsOneWidget);
      final gradients = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .map((decoration) => decoration.gradient)
          .whereType<LinearGradient>();
      expect(
        gradients.any(
          (gradient) =>
              gradient.begin == Alignment.topLeft &&
              gradient.end == Alignment.bottomRight &&
              gradient.colors.length == 3 &&
              gradient.colors[0] == FamiliarEditorialTheme.darkCanvasStops[0] &&
              gradient.colors[1] == FamiliarEditorialTheme.darkCanvasStops[1] &&
              gradient.colors[2] == FamiliarEditorialTheme.darkCanvasStops[2],
        ),
        true,
      );
      await tap(tester, 'projectOrganizerRow:PT$taskId');
      expect(key('projectOrganizerChild:PS$stepId'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
