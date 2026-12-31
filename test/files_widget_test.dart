import 'package:familiar/shared/presentation/familiar_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'quick_notes_widget_test.dart' show key, tap, size, enter, lock;

Future<void> openFiles(WidgetTester tester) async {
  await tap(tester, 'nav:profile');
  await tap(tester, 'profileFiles');
}

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Back').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'personal browser pagination, breadcrumb, scoped search and exact edit',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester);
      await openFiles(tester);
      expect(find.text('20 of 26 entries'), findsOneWidget);
      await tap(tester, 'filesMore');
      expect(find.text('26 of 26 entries'), findsOneWidget);
      await tap(tester, 'fileRow:user:docs');
      await tester.enterText(key('filesSearch'), 'dart');
      await tester.pumpAndSettle();
      expect(find.text('1 of 1 entries'), findsOneWidget);
      await tap(tester, 'fileRow:user:code');
      expect(
        tester.widget<FamiliarTextField>(key('fileBody')).readOnly,
        isTrue,
      );
      await tap(tester, 'fileEdit');
      await tester.enterText(key('fileBody'), 'const demo = 9;\n');
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tap(tester, 'fileSave');
      expect(find.text('v2'), findsOneWidget);
      expect(find.text('Saved locally • demo'), findsOneWidget);
      await back(tester);
      await tap(tester, 'filesRoot');
      await tap(tester, 'filesAssistant');
      expect(key('fileRow:user:welcome'), findsNothing);
      expect(key('fileRow:assistant:welcome'), findsOneWidget);
      await tap(tester, 'fileRow:assistant:media');
      await tap(tester, 'fileRow:assistant:photo');
      expect(
        find.text('Original synthetic illustration, not an uploaded photo'),
        findsOneWidget,
      );
      await back(tester);
      await tap(tester, 'fileRow:assistant:video');
      expect(key('fileUnsupported'), findsOneWidget);
      expect(key('fileEdit'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('project overview opens only its own file tree on tablet', (
    tester,
  ) async {
    size(tester, const Size(1100, 900));
    await enter(tester);
    await tap(tester, 'workspaceOpen');
    await tap(tester, 'workspaceProject:demo-project-library');
    await tap(tester, 'projectOpenFiles');
    expect(key('filesPersonal'), findsNothing);
    expect(key('filesAssistant'), findsNothing);
    expect(key('fileRow:demo-project-library:welcome'), findsOneWidget);
    expect(key('fileRow:demo-project-studio:welcome'), findsNothing);
    await tap(tester, 'fileRow:demo-project-library:welcome');
    expect(key('fileViewerScope'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'dirty discard and lock hide editor, signout resets saved demo version',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await openFiles(tester);
      await tap(tester, 'fileRow:user:welcome');
      await tap(tester, 'fileEdit');
      await tester.enterText(key('fileBody'), 'Saved fixture');
      await tester.pumpAndSettle();
      await tap(tester, 'fileSave');
      await tap(tester, 'fileEdit');
      await tester.enterText(key('fileBody'), 'Discard fixture');
      await tester.pumpAndSettle();
      await tap(tester, 'fileDiscard');
      await tap(tester, 'fileDiscardConfirm');
      expect(
        tester.widget<FamiliarTextField>(key('fileBody')).controller!.text,
        'Saved fixture',
      );
      await tap(tester, 'fileEdit');
      await tester.enterText(key('fileBody'), 'Hidden unsaved fixture');
      await tester.pumpAndSettle();
      await lock(tester);
      expect(key('fileBody'), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await openFiles(tester);
      await tap(tester, 'fileRow:user:welcome');
      expect(
        tester.widget<FamiliarTextField>(key('fileBody')).controller!.text,
        'Saved fixture',
      );
      await back(tester);
      await back(tester);
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await openFiles(tester);
      await tap(tester, 'fileRow:user:welcome');
      expect(
        tester.widget<FamiliarTextField>(key('fileBody')).controller!.text,
        startsWith('# Local fixture'),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
