import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/files/presentation/file_management_screen.dart';
import 'package:familiar/shared/presentation/familiar_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'files_widget_test.dart' show back, openFiles;
import 'quick_notes_widget_test.dart' show enter, key, lock, size, tap;
import 'support/auth_fixtures.dart';

void main() {
  testWidgets(
    'actual profile list view sorts/groups before paging; protected uploads have no actions',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester);
      await openFiles(tester);
      expect(key('fileActions:user:welcome'), findsNothing);
      expect(key('filesTrash'), findsNothing);
      await tap(tester, 'filesViewOptions');
      await tap(tester, 'filesSort:nameDescending');
      await tap(tester, 'filesGroupOption:extension');
      await tap(tester, 'filesApplyViewOptions');
      expect(find.text('Name Z–A · By extension'), findsOneWidget);
      expect(key('filesGroup:ext:txt'), findsOneWidget);
      expect(key('fileRow:user:sample23'), findsOneWidget);
      await tap(tester, 'filesMore');
      expect(find.text('26 of 26 entries'), findsOneWidget);
      await tester.ensureVisible(key('filesSearch'));
      await tester.enterText(key('filesSearch'), 'sample 23');
      await tester.pumpAndSettle();
      expect(key('fileRow:user:sample23'), findsOneWidget);
      expect(key('fileRow:user:sample22'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'assistant working-file copy/move/trash/restore require explicit preview and scope',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester);
      await openFiles(tester);
      await tap(tester, 'filesAssistant');
      await tap(tester, 'fileActions:assistant:welcome');
      await tap(tester, 'fileOperation:copy');
      await tap(tester, 'fileDestination:assistant:docs');
      expect(key('fileOperationPreview'), findsOneWidget);
      expect(find.text('To: Documents'), findsOneWidget);
      await tap(tester, 'fileOperationCancel');
      expect(key('fileOperationReceipt'), findsNothing);
      await tap(tester, 'fileOperation:copy');
      await tap(tester, 'fileDestination:assistant:docs');
      await tap(tester, 'fileOperationConfirm');
      expect(key('fileOperationReceipt'), findsOneWidget);
      await tap(tester, 'fileOperationDone');
      expect(key('fileRow:assistant:welcome'), findsOneWidget);
      await tap(tester, 'fileRow:assistant:docs');
      expect(find.text('Readme.md'), findsOneWidget);
      expect(find.text('3 of 3 entries'), findsOneWidget);
      await tap(tester, 'filesRoot');
      await tap(tester, 'fileActions:assistant:welcome');
      await tap(tester, 'fileOperation:move');
      await tap(tester, 'fileDestination:assistant:media');
      await tap(tester, 'fileOperationConfirm');
      await tap(tester, 'fileOperationDone');
      expect(key('fileRow:assistant:welcome'), findsNothing);
      await tap(tester, 'fileRow:assistant:media');
      await tap(tester, 'fileActions:assistant:welcome');
      await tap(tester, 'fileOperation:trash');
      expect(key('fileOperationPreview'), findsOneWidget);
      await tap(tester, 'fileOperationConfirm');
      await tap(tester, 'fileOperationDone');
      expect(key('fileRow:assistant:welcome'), findsNothing);
      await tap(tester, 'filesTrash');
      await tap(tester, 'fileTrashRow:assistant:welcome');
      expect(find.text('To: Media'), findsOneWidget);
      await tap(tester, 'fileOperationConfirm');
      await tap(tester, 'fileOperationDone');
      expect(key('filesTrashEmpty'), findsOneWidget);
      await back(tester);
      expect(key('fileRow:assistant:welcome'), findsOneWidget);
      expect(key('fileRow:user:welcome'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'project working file scope and 320dp RU 150% explicit confirmation remain accessible',
    (tester) async {
      size(tester, const Size(320, 640));
      final platform = tester.binding.platformDispatcher;
      platform.localesTestValue = [const Locale('ru')];
      platform.textScaleFactorTestValue = 1.5;
      platform.platformBrightnessTestValue = Brightness.dark;
      addTearDown(platform.clearLocalesTestValue);
      addTearDown(platform.clearTextScaleFactorTestValue);
      addTearDown(platform.clearPlatformBrightnessTestValue);
      await enter(tester);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceProject:demo-project-library');
      await tap(tester, 'projectOpenFiles');
      expect(key('filesAssistant'), findsNothing);
      await tap(tester, 'fileActions:demo-project-library:welcome');
      await tap(tester, 'fileOperation:copy');
      expect(key('fileDestination:demo-project-studio:docs'), findsNothing);
      await tap(tester, 'fileDestination:demo-project-library:docs');
      await tester.ensureVisible(key('fileOperationConfirm'));
      await tester.pumpAndSettle();
      expect(key('fileOperationConfirm').hitTestable(), findsOneWidget);
      expect(key('fileOperationPreview'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, 'fileOperationConfirm');
      expect(key('fileOperationReceipt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lock invalidates unopened file plan and same scope preserves unchanged source',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await openFiles(tester);
      await tap(tester, 'filesAssistant');
      await tap(tester, 'fileActions:assistant:welcome');
      await tap(tester, 'fileOperation:trash');
      expect(find.byType(FileManagementScreen), findsOneWidget);
      expect(key('fileOperationConfirm'), findsOneWidget);
      await lock(tester);
      expect(find.byType(FileManagementScreen), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await openFiles(tester);
      await tap(tester, 'filesAssistant');
      expect(key('fileRow:assistant:welcome'), findsOneWidget);
      await tap(tester, 'filesTrash');
      expect(key('filesTrashEmpty'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'actual exchange preview verified bytes pause/resume/cancel and lock clears route',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await openFiles(tester);
      await tap(tester, 'filesExchange');
      expect(key('exchangeUnavailable'), findsOneWidget);
      await tester.ensureVisible(key('exchangeUploadDemo'));
      await tester.tap(key('exchangeUploadDemo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(key('exchangeProgress'), findsOneWidget);
      final first = tester
          .widget<FamiliarLinearProgress>(key('exchangeProgress'))
          .value;
      expect(first, greaterThan(0));
      expect(first, lessThan(1));
      await tester.ensureVisible(key('exchangePause'));
      await tester.pump();
      await tester.tap(key('exchangePause'));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);
      final paused = tester
          .widget<FamiliarLinearProgress>(key('exchangeProgress'))
          .value;
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.widget<FamiliarLinearProgress>(key('exchangeProgress')).value,
        paused,
      );
      await tap(tester, 'exchangeResume');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Fixture checksum verified'), findsOneWidget);
      expect(
        find.text('No real transfer or saved file. Fixture bytes discarded.'),
        findsOneWidget,
      );
      await tester.ensureVisible(key('exchangeDownloadDemo'));
      await tester.tap(key('exchangeDownloadDemo'));
      await tester.pump();
      await tester.ensureVisible(key('exchangeCancel'));
      await tester.pump();
      await tester.tap(key('exchangeCancel'));
      await tester.pumpAndSettle();
      expect(find.text('Cancelled; memory discarded'), findsOneWidget);
      await tester.ensureVisible(key('exchangeUploadDemo'));
      await tester.tap(key('exchangeUploadDemo'));
      await tester.pump();
      await lock(tester);
      expect(key('exchangeStatus'), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await openFiles(tester);
      await tap(tester, 'filesExchange');
      expect(find.text('Ready for fixture preview'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'non-demo owner fixture cannot enable demo file management or transfer',
    (tester) async {
      size(tester, const Size(390, 844));
      await tester.pumpWidget(
        FamiliarApp(
          repository: DemoChatRepository(),
          authRepository: VerifiedAuthFixture(),
          pinProtection: ProtectedPinFixture(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(key('authUsername'), 'fixture-user');
      await tester.enterText(key('authPassword'), 'synthetic-only');
      await tap(tester, 'authSubmit');
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await openFiles(tester);
      await tap(tester, 'filesAssistant');
      expect(key('fileActions:assistant:welcome'), findsNothing);
      expect(key('filesTrash'), findsNothing);
      await tap(tester, 'filesExchange');
      expect(key('exchangeUnavailable'), findsOneWidget);
      expect(key('exchangeUploadDemo'), findsNothing);
      expect(key('exchangeDownloadDemo'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
