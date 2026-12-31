import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/plugins/presentation/plugin_catalog_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/auth_fixtures.dart';
import 'workspace_widget_test.dart' show enter, key, size, tap;

Future<void> openPlugins(WidgetTester tester) async {
  await tap(tester, 'nav:profile');
  await tap(tester, 'profilePlugins');
}

void main() {
  testWidgets(
    'actual profile catalog opens exact version and inert text, no approval or execution',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester);
      await openPlugins(tester);
      expect(find.text('Offline catalog demo'), findsOneWidget);
      expect(find.byType(PluginCatalogScreen), findsOneWidget);
      expect(key('pluginVersion:note_outline@1.0.0#1'), findsOneWidget);
      expect(key('pluginVersion:note_outline@1.0.0#2'), findsOneWidget);
      expect(find.textContaining('Review requested'), findsWidgets);
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Activate'), findsNothing);
      expect(find.text('Run'), findsNothing);
      await tap(tester, 'pluginVersion:note_outline@1.0.0#1');
      expect(find.byType(PluginDetailScreen), findsOneWidget);
      expect(
        find.text('Demo only · not approved · not executable'),
        findsOneWidget,
      );
      expect(find.text('Declared author (unverified)'), findsOneWidget);
      expect(find.text('Content SHA-256 (not a signature)'), findsOneWidget);
      expect(
        find.text(
          'These are declarations, not granted permissions or registered tools.',
        ),
        findsOneWidget,
      );
      await tap(tester, 'pluginFile:instructions.md');
      expect(find.byType(PluginFilePreview), findsOneWidget);
      expect(
        tester.widget<SelectableText>(key('pluginInertText')).data,
        contains('Только описание, не исполнение.'),
      );
      expect(find.byType(TextField), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'pluginVersion:note_outline@1.0.0#2');
      expect(find.text('Draft'), findsOneWidget);
      expect(find.text('Review requested'), findsNothing);
      expect(
        find.text('Revised synthetic draft; no review inherited.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'PIN background hides exact catalog and inert file routes; signout cannot retain them',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await openPlugins(tester);
      await tap(tester, 'pluginVersion:note_outline@1.0.0#1');
      await tap(tester, 'pluginFile:instructions.md');
      expect(key('pluginInertText'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(key('authPin'), findsOneWidget);
      expect(key('pluginInertText'), findsNothing);
      expect(find.byType(PluginDetailScreen), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tap(tester, 'nav:profile');
      await tap(tester, 'authProfileSignOut');
      expect(find.byType(PluginCatalogScreen), findsNothing);
      expect(find.byType(PluginFilePreview), findsNothing);
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await openPlugins(tester);
      expect(find.byType(PluginCatalogScreen), findsOneWidget);
      expect(find.byType(PluginDetailScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'verified synthetic owner session gets unavailable, never demo catalog fallback',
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
      await openPlugins(tester);
      expect(find.text('Catalog unavailable'), findsOneWidget);
      expect(
        find.text(
          'Core has no mobile catalog permission or API. No plugin content was requested.',
        ),
        findsOneWidget,
      );
      expect(find.text('Offline catalog demo'), findsNothing);
      expect(find.text('Note outline'), findsNothing);
      expect(key('pluginVersion:note_outline@1.0.0#1'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  for (final viewport in [const Size(320, 640), const Size(820, 900)]) {
    testWidgets(
      'RU dark 150% list/detail/file remains reachable at ${viewport.width}',
      (tester) async {
        size(tester, viewport);
        final d = tester.binding.platformDispatcher;
        d.localesTestValue = [const Locale('ru')];
        d.platformBrightnessTestValue = Brightness.dark;
        d.textScaleFactorTestValue = 1.5;
        addTearDown(d.clearLocalesTestValue);
        addTearDown(d.clearPlatformBrightnessTestValue);
        addTearDown(d.clearTextScaleFactorTestValue);
        await enter(tester);
        await openPlugins(tester);
        expect(find.text('Демо-каталог без подключения'), findsOneWidget);
        await tap(tester, 'pluginVersion:text_format@1.0.0#1');
        expect(
          find.text('Только демо · не одобрено · не исполняется'),
          findsOneWidget,
        );
        await tap(tester, 'pluginFile:docs/summary.md');
        expect(key('pluginInertText'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
