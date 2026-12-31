import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/quick_notes/presentation/quick_note_editor.dart';
import 'package:familiar/features/quick_notes/presentation/quick_notes_screen.dart';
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

Future<void> openPersonal(WidgetTester tester) async {
  await tap(tester, 'workspaceOpen');
  await tap(tester, 'workspaceNotes:personal');
}

Future<void> openProject(WidgetTester tester, String projectId) async {
  await tap(tester, 'workspaceOpen');
  if (key('workspaceNotes:project:$projectId').evaluate().isEmpty) {
    await tap(tester, 'workspaceToggle:$projectId');
  }
  await tap(tester, 'workspaceNotes:project:$projectId');
}

Future<void> editBody(WidgetTester tester, String body) async {
  await tester.ensureVisible(key('noteBody'));
  await tester.enterText(key('noteBody'), body);
  await tester.pumpAndSettle();
}

Future<void> search(WidgetTester tester, String value) async {
  await tester.enterText(key('notesSearch'), value);
  await tester.pumpAndSettle();
}

Future<void> lock(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'personal notes from drawer, 20-item page, search and explicit markdown save/edit/delete',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester);
      await openPersonal(tester);
      expect(find.text('20 of 24 notes'), findsOneWidget);
      await tap(tester, 'notesMore');
      expect(find.text('24 of 24 notes'), findsOneWidget);
      await tap(tester, 'noteCreate');
      expect(find.byType(QuickNoteEditor), findsOneWidget);
      expect(
        tester.widget<FamiliarTextButton>(key('noteSave')).onPressed,
        isNull,
      );
      await tap(tester, 'noteFormatMarkdown');
      await editBody(tester, '# My sample\n**The exact text**');
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tap(tester, 'noteSave');
      expect(find.byType(QuickNoteEditor), findsNothing);
      expect(find.text('Saved locally · demo'), findsOneWidget);
      await search(tester, 'My sample');
      expect(find.text('1 of 1 notes'), findsOneWidget);
      expect(find.widgetWithText(FamiliarTile, 'My sample'), findsOneWidget);
      final row = find.widgetWithText(FamiliarTile, 'My sample');
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(key('noteCreated'), findsOneWidget);
      expect(key('noteUpdated'), findsOneWidget);
      await tester.enterText(key('noteTitle'), 'Edited title');
      await tap(tester, 'noteSave');
      await search(tester, 'Edited title');
      expect(find.widgetWithText(FamiliarTile, 'Edited title'), findsOneWidget);
      final editedRow = find.widgetWithText(FamiliarTile, 'Edited title');
      final delete = find.descendant(
        of: editedRow,
        matching: find.byIcon(Icons.archive_outlined),
      );
      await tester.tap(delete);
      await tester.pumpAndSettle();
      await tap(tester, 'noteArchiveCancel');
      expect(find.widgetWithText(FamiliarTile, 'Edited title'), findsOneWidget);
      await tester.tap(delete);
      await tester.pumpAndSettle();
      await tap(tester, 'noteArchiveConfirm');
      expect(find.text('No notes'), findsOneWidget);
      expect(find.widgetWithText(FamiliarTile, 'Edited title'), findsNothing);
      await tap(tester, 'notesArchive');
      expect(find.widgetWithText(FamiliarTile, 'Edited title'), findsOneWidget);
      final restore = find.descendant(
        of: find.widgetWithText(FamiliarTile, 'Edited title'),
        matching: find.byIcon(Icons.unarchive_outlined),
      );
      await tester.ensureVisible(restore);
      await tester.tap(restore);
      await tester.pumpAndSettle();
      await tap(tester, 'noteArchiveConfirm');
      expect(find.text('No notes'), findsOneWidget);
      await tap(tester, 'notesActive');
      expect(find.widgetWithText(FamiliarTile, 'Edited title'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'project notes distinct, scoped search and unsaved discard confirm',
    (tester) async {
      size(tester, const Size(320, 640));
      await enter(tester);
      await openProject(tester, 'demo-project-library');
      expect(find.text('Demo: Library'), findsOneWidget);
      expect(find.text('3 of 3 notes'), findsOneWidget);
      await tap(tester, 'noteCreate');
      await editBody(tester, 'Library-only sample');
      await tap(tester, 'noteSave');
      await search(tester, 'Library-only');
      expect(find.text('Library-only sample'), findsWidgets);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await openProject(tester, 'demo-project-studio');
      await search(tester, 'Library-only');
      expect(find.text('No notes'), findsOneWidget);
      await tap(tester, 'noteCreate');
      await editBody(tester, 'Do not keep');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard unsaved changes?'), findsOneWidget);
      await tap(tester, 'noteKeepEditing');
      expect(find.text('Do not keep'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'noteDiscard');
      expect(find.byType(QuickNoteEditor), findsNothing);
      await search(tester, 'Do not keep');
      expect(find.text('No notes'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await openPersonal(tester);
      await search(tester, 'Library-only');
      expect(find.text('No notes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lock closes dirty editor and both routes; saved notes survive same session then reset on signout',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await openPersonal(tester);
      await tap(tester, 'noteCreate');
      await editBody(tester, 'Saved same-session sample');
      await tap(tester, 'noteSave');
      await tap(tester, 'noteCreate');
      await editBody(tester, 'Unsaved hidden sample');
      await lock(tester);
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(find.byType(QuickNoteEditor), findsNothing);
      expect(find.byType(QuickNotesScreen), findsNothing);
      expect(find.text('Unsaved hidden sample'), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await openPersonal(tester);
      await search(tester, 'Saved same-session');
      expect(find.text('Saved same-session sample'), findsWidgets);
      await search(tester, 'Unsaved hidden');
      expect(find.text('No notes'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'nav:profile');
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await openPersonal(tester);
      await search(tester, 'Saved same-session');
      expect(find.text('No notes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Russian dark tablet scope, correct localization and title-only note',
    (tester) async {
      size(tester, const Size(820, 900));
      tester.binding.platformDispatcher.localesTestValue = const [Locale('ru')];
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      addTearDown(
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      await enter(tester);
      await openProject(tester, 'demo-project-studio');
      expect(find.text('Быстрые заметки'), findsOneWidget);
      expect(find.text('Демо: студия'), findsOneWidget);
      await tap(tester, 'noteCreate');
      await tester.enterText(key('noteTitle'), 'Тестовый заголовок');
      await tap(tester, 'noteSave');
      await search(tester, 'Тестовый заголовок');
      expect(find.text('Тестовый заголовок'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
