import 'package:familiar/shared/presentation/familiar_progress.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/projects/presentation/project_overview_screen.dart';
import 'package:flutter/material.dart';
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

Future<void> enter(WidgetTester tester, {bool pin = false}) async {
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
}

Future<void> submit(WidgetTester tester, String text) async {
  await tester.enterText(key('chatInput'), text);
  await tester.pump();
  await tester.tap(key('chatSend'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'narrow drawer collapse, direct chat, last-active tab and no history/draft bleed',
    (tester) async {
      size(tester, const Size(320, 640));
      await enter(tester);
      await submit(tester, 'Personal sample');
      await tester.enterText(key('chatInput'), 'Unsent personal draft');
      await tap(tester, 'workspaceOpen');
      expect(key('workspaceChat:demo-library-reading'), findsNothing);
      await tap(tester, 'workspaceToggle:demo-project-library');
      expect(key('workspaceChat:demo-library-reading'), findsOneWidget);
      await tap(tester, 'workspaceChat:demo-library-reading');
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
      expect(find.text('Personal sample'), findsNothing);
      expect(find.text('Unsent personal draft'), findsNothing);
      await submit(tester, 'Reading sample');
      await tap(tester, 'nav:home');
      await tap(tester, 'nav:chat');
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
      expect(find.text('Reading sample'), findsOneWidget);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceToggle:demo-project-library');
      expect(key('workspaceChat:demo-library-reading'), findsNothing);
      await tap(tester, 'workspaceChat:demo-personal');
      expect(find.text('Personal sample'), findsOneWidget);
      expect(find.text('Reading sample'), findsNothing);
      expect(find.text('Unsent personal draft'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tablet dark project page opens on name; files/context/progress scoped and chat deep link',
    (tester) async {
      size(tester, const Size(820, 900));
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      addTearDown(
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      await enter(tester);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-library');
      expect(find.byType(ProjectOverviewScreen), findsOneWidget);
      expect(find.text('2 of 3 steps'), findsOneWidget);
      expect(
        tester.widget<FamiliarLinearProgress>(key('projectProgress')).value,
        closeTo(2 / 3, .0001),
      );
      expect(key('projectFact:demo-library-fact-1'), findsNothing);
      await tap(tester, 'projectSection:memory');
      expect(key('projectFact:demo-library-fact-1'), findsOneWidget);
      expect(key('projectFact:demo-studio-fact-1'), findsNothing);
      expect(key('projectDemoLabel'), findsOneWidget);
      await tap(tester, 'projectSection:files');
      await tester.ensureVisible(key('projectFile:demo-library-file-1'));
      await tester.pumpAndSettle();
      expect(find.text('reading-list.md'), findsOneWidget);
      expect(find.text('sketch-notes.txt'), findsNothing);
      await tap(tester, 'projectChat:demo-library-review');
      expect(find.byType(ProjectOverviewScreen), findsNothing);
      expect(key('activeChat:demo-library-review'), findsOneWidget);
      await submit(tester, 'Review sample');
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceToggle:demo-project-studio');
      await tap(tester, 'workspaceChat:demo-studio-sketch');
      expect(find.text('Review sample'), findsNothing);
      expect(key('activeChat:demo-studio-sketch'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'background lock closes drawer and overview, restores last chat only within same session; sign-out resets',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceToggle:demo-project-library');
      await tap(tester, 'workspaceChat:demo-library-reading');
      await submit(tester, 'Session scoped sample');
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-library');
      expect(find.byType(ProjectOverviewScreen), findsOneWidget);
      await tap(tester, 'projectSection:memory');
      expect(key('projectFact:demo-library-fact-1'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(find.byType(ProjectOverviewScreen), findsNothing);
      expect(find.text('Session scoped sample'), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
      expect(find.text('Session scoped sample'), findsOneWidget);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-library');
      expect(key('projectFact:demo-library-fact-1'), findsNothing);
      await tester.tap(find.byTooltip('Back').first);
      await tester.pumpAndSettle();
      await tap(tester, 'workspaceOpen');
      expect(key('workspaceDrawer'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(key('workspaceDrawer'), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
      await tap(tester, 'nav:profile');
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      expect(key('activeChat:demo-personal'), findsOneWidget);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceToggle:demo-project-library');
      await tap(tester, 'workspaceChat:demo-library-reading');
      expect(find.text('Session scoped sample'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'open drawer closes when leaving Chat tab; Russian narrow project overview',
    (tester) async {
      size(tester, const Size(320, 640));
      tester.binding.platformDispatcher.localesTestValue = const [Locale('ru')];
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      await enter(tester);
      await tap(tester, 'workspaceOpen');
      expect(key('workspaceDrawer'), findsOneWidget);
      await tap(tester, 'nav:home');
      await tap(tester, 'nav:chat');
      expect(key('workspaceDrawer'), findsNothing);
      expect(key('activeChat:demo-personal'), findsOneWidget);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-studio');
      expect(find.text('Демо: студия'), findsOneWidget);
      expect(find.text('1 из 4 этапов'), findsOneWidget);
      await tap(tester, 'projectChat:demo-studio-layout');
      expect(key('activeChat:demo-studio-layout'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
