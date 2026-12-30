import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';

void main() {
  testWidgets('send and receive demo text, retain conversation across tabs', (
    tester,
  ) async {
    await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
    await tester.enterText(find.byKey(const Key('chatInput')), 'Hello');
    await tester.tap(find.byKey(const Key('chatSend')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Демонстрационный ответ / Demo response'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chat_bubble_outline));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
  });

  testWidgets(
    'user explicitly previews, approves and rejects separate demo actions',
    (tester) async {
      await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
      final button = find.byKey(const Key('demoProposal'));
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final approve = find.byKey(const Key('proposalApprove:demo-1:proposal'));
      final reject = find.byKey(const Key('proposalReject:demo-1:proposal'));
      expect(approve, findsOneWidget);
      expect(reject, findsOneWidget);
      expect(find.text('Demo: approved'), findsNothing);
      await tester.ensureVisible(approve);
      await tester.tap(approve);
      await tester.pump();
      expect(tester.widget<FilledButton>(approve).onPressed, isNull);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Demo: approved'), findsOneWidget);
      expect(approve, findsNothing);
      expect(reject, findsNothing);

      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final secondReject = find.byKey(
        const Key('proposalReject:demo-2:proposal'),
      );
      await tester.ensureVisible(secondReject);
      await tester.pumpAndSettle();
      await tester.tap(secondReject);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Demo: rejected'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.home_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chat_bubble_outline));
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

      await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
      expect(find.bySemanticsLabel('Home'), findsOneWidget);
      expect(find.bySemanticsLabel('Chat'), findsOneWidget);
      expect(find.bySemanticsLabel('Profile'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();
      expect(find.text('Demo mode'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );
}
