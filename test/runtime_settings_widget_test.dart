import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/runtime_settings/presentation/runtime_settings_screen.dart';
import 'package:familiar/features/runtime_settings/domain/runtime_settings.dart';
import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/shared/presentation/familiar_editorial.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workspace_widget_test.dart' show enter, key, size, submit, tap;
import 'runtime_settings_bloc_test.dart' show DeferredModes;

Future<void> openSettings(WidgetTester tester) async {
  await tap(tester, 'nav:profile');
  await tap(tester, 'profileRuntimeSettings');
}

void main() {
  testWidgets(
    'actual profile runtime: pending model, checkpoint, idle and ASR opt-in stay demo',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester);
      await openSettings(tester);
      expect(key('runtimeDemoLabel'), findsOneWidget);
      expect(find.text('Maid'), findsOneWidget);
      expect(find.text('Agent'), findsOneWidget);
      expect(find.text('Selected preview: Maid'), findsOneWidget);
      await tester.ensureVisible(key('runtimeMode:maximum'));
      await tester.pumpAndSettle();
      await tester.tap(key('runtimeMode:maximum'));
      await tester.pump();
      expect(key('runtimePending'), findsOneWidget);
      expect(find.text('Loading preview mode: Agent'), findsOneWidget);
      expect(
        tester
            .widget<FamiliarEditorialChoice>(key('runtimeMode:assistant'))
            .onSelected,
        isNull,
      );
      await tester.pumpAndSettle();
      expect(find.text('Selected preview: Agent'), findsOneWidget);
      expect(
        find.text('Example checkpoint saved in the preview only.'),
        findsOneWidget,
      );
      await tap(tester, 'runtimeIdle:fiveMinutes');
      expect(
        tester
            .widget<FamiliarEditorialChoice>(key('runtimeIdle:fiveMinutes'))
            .selected,
        true,
      );
      await tap(tester, 'runtimeAsrOptIn');
      expect(
        tester.widget<FamiliarSwitchTile>(key('runtimeAsrOptIn')).value,
        true,
      );
      expect(
        find.text('Microphone permission: not requested. No audio collected.'),
        findsOneWidget,
      );
      expect(
        find.text('Model: not bundled. Native integration is not connected.'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'profileRuntimeSettings');
      expect(find.text('Selected preview: Agent'), findsOneWidget);
      await tester.ensureVisible(key('runtimeAsrOptIn'));
      expect(
        tester.widget<FamiliarSwitchTile>(key('runtimeAsrOptIn')).value,
        true,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PIN background closes runtime route, pending change is discarded and signout resets',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await openSettings(tester);
      await tap(tester, 'runtimeIdle:fiveMinutes');
      await tester.ensureVisible(key('runtimeMode:maximum'));
      await tester.pumpAndSettle();
      await tester.tap(key('runtimeMode:maximum'));
      await tester.pump();
      expect(key('runtimePending'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(key('authPin'), findsOneWidget);
      expect(find.byType(RuntimeSettingsScreen), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await openSettings(tester);
      expect(find.text('Selected preview: Maid'), findsOneWidget);
      expect(
        tester
            .widget<FamiliarEditorialChoice>(key('runtimeIdle:fiveMinutes'))
            .selected,
        true,
      );
      await tap(tester, 'runtimeMode:maximum');
      await tap(tester, 'runtimeAsrOptIn');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await openSettings(tester);
      expect(find.text('Selected preview: Maid'), findsOneWidget);
      expect(
        tester
            .widget<FamiliarEditorialChoice>(key('runtimeIdle:tenMinutes'))
            .selected,
        true,
      );
      await tester.ensureVisible(key('runtimeAsrOptIn'));
      expect(
        tester.widget<FamiliarSwitchTile>(key('runtimeAsrOptIn')).value,
        false,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final viewport in [const Size(320, 640), const Size(820, 900)]) {
    testWidgets('Russian dark enlarged runtime settings at ${viewport.width}', (
      tester,
    ) async {
      size(tester, viewport);
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.localesTestValue = [const Locale('ru')];
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      dispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(dispatcher.clearLocalesTestValue);
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      addTearDown(dispatcher.clearTextScaleFactorTestValue);
      await enter(tester);
      await openSettings(tester);
      expect(find.text('Режим работы и голос'), findsWidgets);
      await tap(tester, 'runtimeMode:maximum');
      expect(find.text('Выбранный деморежим: Agent'), findsOneWidget);
      await tap(tester, 'runtimeIdle:disabled');
      await tap(tester, 'runtimeAsrOptIn');
      expect(
        tester.widget<FamiliarSwitchTile>(key('runtimeAsrOptIn')).value,
        true,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'backend fixture load failure visibly blocks mode until explicit recovery',
    (tester) async {
      size(tester, const Size(390, 844));
      final modes = DeferredModes();
      await tester.pumpWidget(
        FamiliarApp(
          repository: DemoChatRepository(),
          runtimeModePreviewRepository: modes,
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await submit(tester, 'Conversation before failed switch');
      await tester.enterText(key('chatInput'), 'Unfinished chat draft');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileOrganizer');
      await tap(tester, 'organizerCreate');
      await tap(tester, 'organizerKind');
      await tester.tap(find.text('Assignment').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        key('organizerTitle'),
        'Unfinished local assignment',
      );
      await tap(tester, 'organizerSave');
      expect(find.text('Unfinished local assignment'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'profileRuntimeSettings');
      await tester.ensureVisible(key('runtimeMode:maximum'));
      await tester.pumpAndSettle();
      await tester.tap(key('runtimeMode:maximum'));
      await tester.pump();
      expect(key('runtimePending'), findsOneWidget);
      modes.switches.single.completeError(
        const RuntimeSettingsException(
          RuntimeSettingsFailure.loadFailedRecoveryBlocked,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Last confirmed preview: Maid'), findsOneWidget);
      expect(
        find.text(
          'Preview load failed; recovery blocked. No active mode is confirmed.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FamiliarEditorialChoice>(key('runtimeMode:assistant'))
            .selected,
        false,
      );
      expect(
        tester
            .widget<FamiliarEditorialChoice>(key('runtimeMode:maximum'))
            .selected,
        false,
      );
      expect(
        tester
            .widget<FamiliarEditorialChoice>(key('runtimeMode:maximum'))
            .onSelected,
        isNull,
      );
      expect(key('runtimeRecoverAssistant'), findsOneWidget);
      await tester.ensureVisible(key('runtimeRecoverAssistant'));
      await tester.pumpAndSettle();
      await tester.tap(key('runtimeRecoverAssistant'));
      await tester.pump();
      expect(key('runtimePending'), findsOneWidget);
      modes.recoveryRequests.single.complete(const RuntimeModeSnapshot());
      await tester.pumpAndSettle();
      expect(find.text('Selected preview: Maid'), findsOneWidget);
      expect(
        find.text(
          'Maid restored in the preview. Unfinished work is preserved.',
        ),
        findsOneWidget,
      );
      final viewport = tester.getRect(find.byType(ListView).last);
      expect(
        viewport.contains(tester.getCenter(key('runtimeModeStatus'))),
        true,
      );
      expect(key('runtimeRecoverAssistant'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'profileOrganizer');
      expect(find.text('Unfinished local assignment'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'nav:chat');
      expect(find.text('Conversation before failed switch'), findsOneWidget);
      expect(find.text('Unfinished chat draft'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
