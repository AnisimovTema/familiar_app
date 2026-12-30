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
  testWidgets(
    'multiline composer groups voice, retains draft, and explicit send remains reachable with IME',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _enterDemo(tester);
      final composer = find.byKey(const Key('chatComposer'));
      final input = find.byKey(const Key('chatInput'));
      final send = find.byKey(const Key('chatSend'));
      final voice = find.byKey(const Key('voiceMic'));
      expect(find.descendant(of: composer, matching: voice), findsOneWidget);
      expect(find.descendant(of: composer, matching: send), findsOneWidget);
      await tester.ensureVisible(input);
      await tester.pumpAndSettle();
      final box = tester.getSize(input);
      await tester.enterText(input, 'First line\nSecond line');
      await tester.pump();
      expect(tester.getSize(input).height, greaterThan(box.height));
      // Above four lines, keep editing inside the bounded multiline viewport.
      await tester.enterText(input, List.filled(6, 'line').join('\n'));
      await tester.pump();
      final boundedHeight = tester.getSize(input).height;
      await tester.enterText(input, List.filled(12, 'line').join('\n'));
      await tester.pump();
      expect(tester.getSize(input).height, boundedHeight);
      final fieldScroll = find.descendant(
        of: input,
        matching: find.byType(Scrollable),
      );
      expect(
        tester.state<ScrollableState>(fieldScroll).position.maxScrollExtent,
        greaterThan(0),
      );
      await tester.enterText(input, 'First line\nSecond line');
      await tester.pump();
      final editable = find.descendant(
        of: input,
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(editable).textInputAction,
        TextInputAction.newline,
      );
      expect(find.byKey(const Key('chatEmptyHint')), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      await tester.pumpAndSettle();
      await tester.ensureVisible(send);
      await tester.pumpAndSettle();
      expect(send.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(send).dy, lessThanOrEqualTo(390));
      expect(
        tester.widget<EditableText>(editable).controller.text,
        'First line\nSecond line',
      );
      await tester.tap(send);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('First line\nSecond line'), findsOneWidget);
      expect(find.byKey(const Key('chatEmptyHint')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'large-text short chat scrolls composer above floating navigation',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _enterDemo(tester);
      final input = find.byKey(const Key('chatInput'));
      final send = find.byKey(const Key('chatSend'));
      await tester.ensureVisible(send);
      await tester.pumpAndSettle();
      expect(send.hitTestable(), findsOneWidget);
      expect(
        tester.getBottomLeft(send).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.byKey(const Key('nav:chat'))).dy,
        ),
      );
      await tester.enterText(input, 'Reachable');
      await tester.pump();
      await tester.tap(send);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Reachable'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('composer accent appears only while editing and draft survives', (
    tester,
  ) async {
    await _enterDemo(tester);
    final input = find.byKey(const Key('chatInput'));
    final ring = find.byKey(const Key('chatComposerFocus'));
    final inner = find.descendant(
      of: input,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Container && widget.foregroundDecoration is BoxDecoration,
      ),
    );
    Color innerColor() =>
        ((tester.widget<Container>(inner).foregroundDecoration!
                        as BoxDecoration)
                    .border!
                as Border)
            .top
            .color;
    Color color() =>
        ((tester.widget<Container>(ring).foregroundDecoration! as BoxDecoration)
                    .border!
                as Border)
            .top
            .color;
    expect(ring, findsOneWidget);
    expect(color(), Colors.transparent);
    await tester.enterText(input, 'Unsent draft');
    await tester.pump();
    expect(color(), isNot(Colors.transparent));
    expect(innerColor(), Colors.transparent);
    expect(
      tester.getSize(input).width,
      greaterThan(tester.getSize(ring).width - 16),
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(color(), Colors.transparent);
    expect(find.text('Unsent draft'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('send and receive demo text, retain conversation across tabs', (
    tester,
  ) async {
    await _enterDemo(tester);
    expect(find.byKey(const Key('chatEmptyHint')), findsOneWidget);
    final send = find.byKey(const Key('chatSend'));
    expect(tester.widget<FamiliarPressable>(send).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('chatInput')), 'Hello');
    await tester.pump();
    expect(tester.widget<FamiliarPressable>(send).onPressed, isNotNull);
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
