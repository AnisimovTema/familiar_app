import 'package:familiar/features/organizer/presentation/organizer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workspace_widget_test.dart' show enter, key, size, tap;

TextField input(WidgetTester tester) => tester.widget<TextField>(
  find.descendant(of: key('chatInput'), matching: find.byType(TextField)),
);

void main() {
  testWidgets(
    'Home reaches exact last project chat and existing organizer route',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceToggle:demo-project-library');
      await tap(tester, 'workspaceChat:demo-library-reading');
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
      await tap(tester, 'nav:home');

      expect(key('homeLocalDate'), findsOneWidget);
      expect(key('feedGroup:attention'), findsOneWidget);
      expect(key('homeContinueChat'), findsOneWidget);
      final text = tester.widgetList<Text>(
        find.descendant(
          of: key('homeContinueChat'),
          matching: find.byType(Text),
        ),
      );
      expect(text.any((t) => t.data?.contains('Library') ?? false), isTrue);
      expect(
        tester.getTopLeft(key('feedGroup:today')).dy,
        lessThan(tester.getTopLeft(key('quickEdit')).dy),
      );
      await tap(tester, 'homeContinueChat');
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
      await tap(tester, 'nav:home');
      await tap(tester, 'homeOpenOrganizer');
      expect(find.byType(OrganizerScreen), findsOneWidget);
      expect(key('organizerCreate'), findsOneWidget);
      // Same app-owned route, not a second organizer store or navigation stack.
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(key('homeContinueChat'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('draft beginning focuses native input, never sends or replaces', (
    tester,
  ) async {
    size(tester, const Size(390, 844));
    await enter(tester);
    await tap(tester, 'chatDraftPlan');
    final field = input(tester);
    expect(field.controller!.text, 'Help me plan today.');
    expect(field.focusNode!.hasFocus, isTrue);
    expect(
      field.controller!.selection.baseOffset,
      field.controller!.text.length,
    );
    expect(key('chatDraftPlan'), findsNothing);
    expect(find.text('Демонстрационный ответ / Demo response'), findsNothing);
    await tester.enterText(key('chatInput'), 'My own plan');
    await tester.pumpAndSettle();
    expect(key('chatDraftQuestion'), findsNothing);
    expect(input(tester).controller!.text, 'My own plan');
    await tap(tester, 'chatSend');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('My own plan'), findsOneWidget);
    expect(key('chatDraftQuestion'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('320dp Russian 150% draft and IME send remain reachable', (
    tester,
  ) async {
    size(tester, const Size(320, 640));
    final platform = tester.binding.platformDispatcher;
    platform.localesTestValue = [const Locale('ru')];
    platform.textScaleFactorTestValue = 1.5;
    platform.platformBrightnessTestValue = Brightness.dark;
    addTearDown(platform.clearLocalesTestValue);
    addTearDown(platform.clearTextScaleFactorTestValue);
    addTearDown(platform.clearPlatformBrightnessTestValue);
    await enter(tester);
    await tap(tester, 'chatDraftQuestion');
    expect(input(tester).controller!.text, 'Помоги разобраться: ');
    expect(input(tester).focusNode!.hasFocus, isTrue);
    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(key('chatSend'));
    await tester.pumpAndSettle();
    expect(key('chatSend').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.enterText(key('chatInput'), '');
    await tester.pumpAndSettle();
    await tester.ensureVisible(key('chatDraftPlan'));
    await tester.pumpAndSettle();
    expect(key('chatDraftPlan').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('draft starter remains exact to chat and clears on lock', (
    tester,
  ) async {
    size(tester, const Size(390, 844));
    await enter(tester, pin: true);
    await tap(tester, 'chatDraftPlan');
    expect(input(tester).controller!.text, isNotEmpty);
    await tap(tester, 'workspaceOpen');
    await tap(tester, 'workspaceToggle:demo-project-library');
    await tap(tester, 'workspaceChat:demo-library-reading');
    expect(input(tester).controller!.text, isEmpty);
    await tap(tester, 'chatDraftQuestion');
    expect(input(tester).controller!.text, 'Help me think through: ');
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
    expect(key('chatInput'), findsNothing);
    expect(key('chatDraftPlan'), findsNothing);
    expect(find.text('Familiar is locked'), findsOneWidget);
    await tester.enterText(key('authPin'), '123456');
    await tap(tester, 'authPinSubmit');
    expect(input(tester).controller!.text, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
