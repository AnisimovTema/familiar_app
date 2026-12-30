import 'package:familiar/features/profile/presentation/credits_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workspace_widget_test.dart' show enter, key, size, tap;

void main() {
  testWidgets(
    'credits are local and copy only the exact creator and license links on tap',
    (tester) async {
      final copied = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await enter(tester);
      await tap(tester, 'nav:profile');
      expect(copied, isEmpty);
      await tap(tester, 'profileCredits');
      expect(find.text('Credits and licenses'), findsWidgets);
      expect(find.text('Streamline Core Line'), findsOneWidget);
      expect(
        find.textContaining('39 verified Core Line icons'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'remaining 12 artwork selections are not yet verified',
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(SelectableText, CreditsScreen.creatorUrl),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(SelectableText, CreditsScreen.licenseUrl),
        findsOneWidget,
      );
      expect(copied, isEmpty);
      await tap(tester, 'creditsCopyCreator');
      expect(copied, [CreditsScreen.creatorUrl]);
      expect(find.text('Link copied'), findsOneWidget);
      await tap(tester, 'creditsCopyLicense');
      expect(copied, [CreditsScreen.creatorUrl, CreditsScreen.licenseUrl]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RU dark 320px 200% text and a denied clipboard copy stay usable',
    (tester) async {
      size(tester, const Size(320, 640));
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.localesTestValue = [const Locale('ru')];
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      dispatcher.textScaleFactorTestValue = 2;
      addTearDown(dispatcher.clearLocalesTestValue);
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      addTearDown(dispatcher.clearTextScaleFactorTestValue);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var attempts = 0;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          attempts++;
          throw PlatformException(code: 'clipboard-denied');
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await enter(tester);
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileCredits');
      expect(find.text('Авторы и лицензии'), findsWidgets);
      expect(attempts, 0);
      await tap(tester, 'creditsCopyLicense');
      expect(attempts, 1);
      expect(key('creditsCopyFeedback'), findsOneWidget);
      await tester.ensureVisible(key('creditsCopyFeedback'));
      await tester.pumpAndSettle();
      expect(
        find.text('Не удалось скопировать. Выделите адрес вручную.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('background lock dismisses credits route when PIN enabled', (
    tester,
  ) async {
    await enter(tester, pin: true);
    await tap(tester, 'nav:profile');
    await tap(tester, 'profileCredits');
    expect(find.byType(CreditsScreen), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(CreditsScreen), findsNothing);
    expect(key('authPin'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
