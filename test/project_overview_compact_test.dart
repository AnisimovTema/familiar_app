import 'package:familiar/shared/presentation/familiar_progress.dart';
import 'package:familiar/features/projects/data/demo_workspace_repository.dart';
import 'package:familiar/features/projects/presentation/project_overview_screen.dart';
import 'package:familiar/features/projects/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'workspace_widget_test.dart' show size, enter, tap, key;

void main() {
  for (final s in [const Size(320, 640), const Size(390, 844)]) {
    testWidgets(
      'phone overview keeps direct chats near top and files one tap away $s',
      (tester) async {
        size(tester, s);
        await enter(tester);
        await tap(tester, 'workspaceOpen');
        await tap(tester, 'workspaceProject:demo-project-library');
        final firstChat = tester.getRect(
          key('projectChat:demo-library-reading'),
        );
        final file = tester.getRect(key('projectOpenFiles'));
        final viewport = tester.getRect(find.byType(ListView).last);
        debugPrint(
          'Compact ${s.width}x${s.height}: list ${viewport.top}..${viewport.bottom}, chat ${firstChat.top}..${firstChat.bottom}, file action ${file.top}..${file.bottom}',
        );
        expect(firstChat.bottom, lessThanOrEqualTo(viewport.bottom));
        // Both common destinations fit in the initial phone viewport.
        expect(file.bottom, lessThanOrEqualTo(viewport.bottom));
        expect(key('projectProgress'), findsOneWidget);
        expect(find.text('2 of 3 steps'), findsOneWidget);
        for (final section in ['steps', 'instructions', 'memory', 'files']) {
          expect(key('projectSection:$section'), findsOneWidget);
        }
        expect(key('projectFact:demo-library-fact-1'), findsNothing);
        expect(key('projectFile:demo-library-file-1'), findsNothing);
        await tap(tester, 'projectSection:memory');
        expect(key('projectFact:demo-library-fact-1'), findsOneWidget);
        expect(key('projectFact:demo-studio-fact-1'), findsNothing);
        await tap(tester, 'projectSection:memory');
        expect(key('projectFact:demo-library-fact-1'), findsNothing);
        await tap(tester, 'projectSection:instructions');
        expect(
          find.text('Use only materials from this project.'),
          findsOneWidget,
        );
        await tap(tester, 'projectSection:steps');
        expect(find.text('Review the order'), findsOneWidget);
        await tap(tester, 'projectSection:files');
        expect(key('projectFile:demo-library-file-1'), findsOneWidget);
        expect(key('projectFile:demo-studio-file-1'), findsNothing);
        await tap(tester, 'projectChat:demo-library-review');
        expect(key('activeChat:demo-library-review'), findsOneWidget);
        expect(find.byType(ProjectOverviewScreen), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'route-local expansion resets on switching project; direct drawer chat remains direct',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-library');
      await tap(tester, 'projectSection:memory');
      expect(key('projectFact:demo-library-fact-1'), findsOneWidget);
      // Use the feature page back control; the workspace drawer must not be a new route.
      await tester.tap(find.byTooltip('Back').first);
      await tester.pumpAndSettle();
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-studio');
      expect(key('projectFact:demo-studio-fact-1'), findsNothing);
      expect(key('projectFact:demo-library-fact-1'), findsNothing);
      await tap(tester, 'projectSection:memory');
      expect(key('projectFact:demo-studio-fact-1'), findsOneWidget);
      expect(key('projectFact:demo-library-fact-1'), findsNothing);
      await tap(tester, 'projectChat:demo-studio-layout');
      expect(key('activeChat:demo-studio-layout'), findsOneWidget);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceToggle:demo-project-library');
      await tap(tester, 'workspaceChat:demo-library-reading');
      expect(find.byType(ProjectOverviewScreen), findsNothing);
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
    },
  );
  testWidgets(
    'overview cannot render other membership even from wider synthetic catalogue',
    (tester) async {
      size(tester, const Size(820, 900));
      final catalog = const DemoWorkspaceRepository(russian: false).load();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: ProjectOverviewScreen(
            project: catalog.projects.first,
            chats: catalog.chats,
            onOpenChat: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(key('projectChat:demo-library-reading'), findsOneWidget);
      expect(key('projectChat:demo-personal'), findsNothing);
      expect(key('projectChat:demo-studio-layout'), findsNothing);
      expect(key('projectOpenFiles'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Russian dark system theme with large text keeps collapsible tiles operable',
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
      await enter(tester);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-library');
      expect(find.text('Демо: библиотека'), findsOneWidget);
      expect(find.text('2 из 3 этапов'), findsOneWidget);
      await tap(tester, 'projectSection:instructions');
      expect(
        find.text('Учитывать только материалы этого проекта.'),
        findsOneWidget,
      );
      await tap(tester, 'projectSection:memory');
      expect(key('projectFact:demo-library-fact-1'), findsOneWidget);
      await tap(tester, 'projectSection:files');
      expect(key('projectFile:demo-library-file-1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'empty demo project reports honest empty sections without invented tasks or files',
    (tester) async {
      size(tester, const Size(390, 844));
      final empty = WorkspaceProject(
        id: 'empty-fixture',
        title: 'Empty fixture',
        description: 'Synthetic',
        summary: 'No sample steps',
        steps: const [],
        instructions: const [],
        context: const [],
        files: const [],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ProjectOverviewScreen(
            project: empty,
            chats: const [],
            onOpenChat: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No project chats yet.'), findsOneWidget);
      expect(
        tester.widget<FamiliarLinearProgress>(key('projectProgress')).value,
        0,
      );
      await tap(tester, 'projectSection:steps');
      expect(find.text('No steps yet.'), findsOneWidget);
      await tap(tester, 'projectSection:instructions');
      expect(find.text('No shared instructions yet.'), findsOneWidget);
      await tap(tester, 'projectSection:memory');
      expect(find.text('No context facts yet.'), findsOneWidget);
      await tap(tester, 'projectSection:files');
      expect(find.text('No project files yet.'), findsOneWidget);
      expect(key('projectOpenFiles'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
