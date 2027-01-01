import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:flutter/gestures.dart';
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

String status(WidgetTester tester) =>
    tester.widget<Text>(key('voiceStatus')).data!;
Future<TestGesture> hold(WidgetTester tester) async {
  final gesture = await tester.startGesture(tester.getCenter(key('voiceMic')));
  await tester.pump();
  return gesture;
}

void main() {
  testWidgets(
    'short tap and secondary mouse button never send; hold and release synthetic turn only',
    (tester) async {
      size(tester, const Size(320, 640));
      await enter(tester);
      expect(find.text('No microphone used'), findsOneWidget);
      expect(status(tester), 'Voice demo');
      await tap(tester, 'voiceMic');
      expect(status(tester), 'Voice demo');
      final mouse = await tester.startGesture(
        tester.getCenter(key('voiceMic')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pump(const Duration(milliseconds: 350));
      await mouse.up(timeStamp: const Duration(milliseconds: 350));
      await tester.pump();
      expect(status(tester), 'Voice demo');
      final gesture = await hold(tester);
      expect(status(tester), 'Listening state · demo');
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Sample voice text…'), findsOneWidget);
      await gesture.up(timeStamp: const Duration(milliseconds: 400));
      await tester.pump();
      expect(status(tester), 'Transcribing · demo');
      await tester.pump(const Duration(milliseconds: 200));
      expect(status(tester), 'Text reply · silent demo');
      expect(find.text('Speaking state · silent demo'), findsNothing);
      expect(key('voiceInterrupt'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(status(tester), 'Voice demo');
      expect(find.text('Demo reply: voice flow completed.'), findsOneWidget);
      // Fixture is local to voice panel and never appended to real chat transport.
      expect(find.text('Synthetic voice transcript.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'upward lock release does not send; explicit stop/send, interrupt and cancel controls',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester);
      final gesture = await hold(tester);
      await gesture.moveBy(const Offset(0, -90));
      await tester.pump();
      expect(status(tester), 'Locked capture · demo');
      await gesture.up(timeStamp: const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 800));
      expect(status(tester), 'Locked capture · demo');
      expect(key('voiceStopSend'), findsOneWidget);
      await tester.tap(key('voiceStopSend'));
      await tester.pump();
      expect(status(tester), 'Transcribing · demo');
      await tester.pump(const Duration(milliseconds: 200));
      expect(status(tester), 'Text reply · silent demo');
      expect(find.text('Speaking state · silent demo'), findsNothing);
      await tester.tap(key('voiceInterrupt'));
      await tester.pump();
      expect(status(tester), 'Interrupted · demo');
      await tester.pump(const Duration(seconds: 1));
      expect(status(tester), 'Interrupted · demo');
      expect(find.text('Demo reply: voice flow completed.'), findsNothing);
      await tap(tester, 'voiceHandsFree');
      expect(status(tester), 'Locked capture · demo');
      await tap(tester, 'voiceCancel');
      expect(status(tester), 'Voice demo');
      expect(key('voiceFixtureText'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('side swipe and pointer cancellation abort without send', (
    tester,
  ) async {
    size(tester, const Size(320, 640));
    await enter(tester);
    final first = await hold(tester);
    await first.moveBy(const Offset(90, 0));
    await tester.pump();
    expect(status(tester), 'Voice demo');
    await first.up(timeStamp: const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 800));
    expect(key('voiceFixtureText'), findsNothing);
    final second = await hold(tester);
    await second.cancel();
    await tester.pump(const Duration(milliseconds: 800));
    expect(status(tester), 'Voice demo');
    expect(key('voiceFixtureText'), findsNothing);
    final third = await hold(tester);
    await third.moveBy(const Offset(0, -90));
    await tester.pump();
    expect(status(tester), 'Locked capture · demo');
    await third.cancel();
    await tester.pump();
    expect(status(tester), 'Voice demo');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'drawer, project navigation, tabs, background PIN lock and sign-out clear voice state',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await tap(tester, 'voiceHandsFree');
      await tester.pump(const Duration(milliseconds: 150));
      expect(key('voiceFixtureText'), findsOneWidget);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceToggle:demo-project-library');
      await tap(tester, 'workspaceChat:demo-library-reading');
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
      expect(status(tester), 'Voice demo');
      expect(key('voiceFixtureText'), findsNothing);
      await tap(tester, 'voiceHandsFree');
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceNotes:project:demo-project-library');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(status(tester), 'Voice demo');
      await tap(tester, 'voiceHandsFree');
      await tap(tester, 'nav:home');
      await tap(tester, 'nav:chat');
      expect(status(tester), 'Voice demo');
      await tap(tester, 'voiceHandsFree');
      await tester.tap(key('voiceStopSend'));
      await tester.pump();
      expect(status(tester), 'Transcribing · demo');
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
      expect(find.text('Familiar is locked'), findsOneWidget);
      expect(key('voiceStatus'), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
      expect(status(tester), 'Voice demo');
      expect(key('voiceFixtureText'), findsNothing);
      await tap(tester, 'nav:profile');
      await tap(tester, 'authProfileSignOut');
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      expect(key('activeChat:demo-personal'), findsOneWidget);
      expect(status(tester), 'Voice demo');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Russian dark tablet accessible hands-free control and lifecycle without PIN',
    (tester) async {
      size(tester, const Size(820, 900));
      tester.binding.platformDispatcher.localesTestValue = const [Locale('ru')];
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      addTearDown(
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      final semantics = tester.ensureSemantics();
      await enter(tester);
      expect(find.text('Микрофон не используется'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Начать голосовую демоверсию без микрофона'),
        findsOneWidget,
      );
      expect(find.byTooltip('Начать с фиксацией'), findsOneWidget);
      await tap(tester, 'voiceHandsFree');
      expect(status(tester), 'Зафиксировано · демо');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(status(tester), 'Демо-голос');
      expect(key('voiceFixtureText'), findsNothing);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );
  testWidgets(
    'narrow chat proposal remains reachable with voice control and does not start voice',
    (tester) async {
      size(tester, const Size(320, 640));
      await enter(tester);
      await tap(tester, 'chatDemoTools');
      await tester.tap(key('demoProposal'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final approve = find.widgetWithText(FamiliarFilledButton, 'Approve');
      await tester.ensureVisible(approve);
      await tester.pumpAndSettle();
      await tester.tap(approve);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(find.text('Demo: approved'), findsOneWidget);
      expect(status(tester), 'Voice demo');
      expect(key('voiceFixtureText'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
