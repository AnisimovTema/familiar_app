import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';

Future<void> _enterDemo(WidgetTester tester) async {
  await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
  await tester.pumpAndSettle();
  final enter = find.byKey(const Key('authDemoEntry'));
  await tester.ensureVisible(enter);
  await tester.pumpAndSettle();
  await tester.tap(enter);
  await tester.pumpAndSettle();
  final skip = find.byKey(const Key('authSkipDemoPin'));
  await tester.ensureVisible(skip);
  await tester.pumpAndSettle();
  await tester.tap(skip);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('send and receive demo text, retain conversation across tabs', (
    tester,
  ) async {
    await _enterDemo(tester);
    expect(find.byKey(const Key('chatEmptyHint')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('chatInput')), 'Hello');
    await tester.tap(find.byKey(const Key('chatSend')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Hello'), findsOneWidget);
    expect(find.byKey(const Key('chatEmptyHint')), findsNothing);
    expect(find.text('Демонстрационный ответ / Demo response'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
    await tester.tap(find.byKey(const Key('nav:home')));
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav:chat')));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(find.byKey(const Key('chatEmptyHint')), findsNothing);
  });

  testWidgets(
    'user explicitly previews, approves and rejects separate demo actions',
    (tester) async {
      await _enterDemo(tester);
      expect(find.byKey(const Key('demoProposal')), findsNothing);
      await tester.tap(find.byKey(const Key('chatDemoTools')));
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('demoProposal'));
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final approve = find.widgetWithText(FamiliarFilledButton, 'Approve');
      final reject = find.widgetWithText(FamiliarOutlinedButton, 'Reject');
      expect(approve, findsOneWidget);
      expect(reject, findsOneWidget);
      expect(find.text('Demo: approved'), findsNothing);
      await tester.ensureVisible(approve);
      // The voice control reduces the scroll viewport; render the scroll
      // position before requiring a real hit on the approval button.
      await tester.pumpAndSettle();
      await tester.tap(approve);
      await tester.pump();
      expect(tester.widget<FamiliarFilledButton>(approve).onPressed, isNull);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Demo: approved'), findsOneWidget);
      expect(approve, findsNothing);
      expect(reject, findsNothing);

      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final secondReject = find.widgetWithText(
        FamiliarOutlinedButton,
        'Reject',
      );
      await tester.ensureVisible(secondReject);
      await tester.pumpAndSettle();
      await tester.tap(secondReject);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Demo: rejected'), findsOneWidget);
      await tester.tap(find.byKey(const Key('nav:home')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav:chat')));
      await tester.pumpAndSettle();
      expect(find.text('Demo: rejected'), findsOneWidget);
    },
  );

  testWidgets(
    'glass navigation has three accessible icon tabs in narrow dark layout',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      final semantics = tester.ensureSemantics();

      await _enterDemo(tester);
      expect(find.bySemanticsLabel('Home'), findsOneWidget);
      expect(find.bySemanticsLabel('Chat'), findsOneWidget);
      expect(find.bySemanticsLabel('Profile'), findsOneWidget);
      for (final id in ['home', 'chat', 'profile']) {
        expect(
          find.descendant(
            of: find.byKey(Key('nav:$id')),
            matching: find.byType(Text),
          ),
          findsNothing,
        );
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('nav:profile')));
      await tester.pumpAndSettle();
      expect(find.text('Demo · offline'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );
}
