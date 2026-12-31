import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/chat/domain/outgoing_receipt.dart';
import 'package:familiar/features/chat/presentation/outgoing_receipt_mark.dart';
import 'package:familiar/shared/presentation/familiar_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'outgoing_receipt_test.dart' show NoAckRepository;
import 'support/auth_fixtures.dart';
import 'workspace_widget_test.dart' show enter, key, size, tap;

Finder mark() => find.byType(OutgoingReceiptMark);
OutgoingStatus status(WidgetTester tester) =>
    tester.widget<OutgoingReceiptMark>(mark()).status;
int visibleChecks(WidgetTester tester) => tester
    .widgetList<FamiliarIcon>(
      find.descendant(of: mark(), matching: find.byType(FamiliarIcon)),
    )
    .where((v) => v.glyph == FamiliarGlyph.check)
    .length;
Future<void> send(WidgetTester tester, String text) async {
  final input = key('chatInput'), button = key('chatSend');
  await tester.ensureVisible(input);
  await tester.pumpAndSettle();
  await tester.enterText(input, text);
  await tester.pump();
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 10));
}

void main() {
  for (final viewport in [
    const Size(390, 844),
    const Size(320, 640),
    const Size(820, 900),
  ]) {
    testWidgets(
      'actual demo sends one then two labeled synthetic checks at ${viewport.width}',
      (tester) async {
        size(tester, viewport);
        final d = tester.binding.platformDispatcher;
        if (viewport.width == 320) {
          d.textScaleFactorTestValue = 1.5;
          addTearDown(d.clearTextScaleFactorTestValue);
        }
        if (viewport.width != 390) {
          d.localesTestValue = [const Locale('ru')];
          d.platformBrightnessTestValue = Brightness.dark;
          addTearDown(d.clearLocalesTestValue);
          addTearDown(d.clearPlatformBrightnessTestValue);
        }
        final semantics = tester.ensureSemantics();
        await enter(tester);
        await send(tester, 'Receipt sample');
        expect(mark(), findsOneWidget);
        expect(status(tester).kind, OutgoingStatusKind.delivered);
        expect(status(tester).synthetic, isTrue);
        expect(visibleChecks(tester), 1);
        await tester.ensureVisible(mark());
        await tester.pump();
        expect(
          find.bySemanticsLabel(
            viewport.width == 390 ? 'Demo: Delivered' : 'Демо: Доставлено',
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(status(tester).kind, OutgoingStatusKind.read);
        expect(visibleChecks(tester), 2);
        await tester.ensureVisible(mark());
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel(
            viewport.width == 390 ? 'Demo: Read' : 'Демо: Прочитано',
          ),
          findsOneWidget,
        );
        await tester.ensureVisible(mark());
        await tester.pumpAndSettle();
        expect(mark().hitTestable(), findsOneWidget);
        if (viewport.width == 320) {
          // The existing accessibility layout scrolls the complete chat
          // chrome on short viewports. Restore its top after sending;
          // both title lines must remain reachable without text shrinking.
          final title = find.text('Личный чат');
          await tester.ensureVisible(title);
          await tester.pumpAndSettle();
          expect(title.hitTestable(), findsOneWidget);
          final titleRect = tester.getRect(title);
          expect(titleRect.top, greaterThanOrEqualTo(0));
          expect(titleRect.bottom, lessThan(viewport.height));
          expect(mark().hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        semantics.dispose();
      },
    );
  }
  for (final accepted in [false, true]) {
    testWidgets(
      'non-receipt fixture ${accepted ? 'persisted row' : 'final answer'} never shows a check',
      (tester) async {
        size(tester, const Size(390, 844));
        await tester.pumpWidget(
          FamiliarApp(repository: NoAckRepository(accepted: accepted)),
        );
        await tester.pumpAndSettle();
        await tap(tester, 'authDemoEntry');
        await tap(tester, 'authSkipDemoPin');
        await send(tester, 'No receipt');
        await tester.pumpAndSettle();
        expect(mark(), findsOneWidget);
        expect(
          status(tester).kind,
          accepted ? OutgoingStatusKind.accepted : OutgoingStatusKind.unknown,
        );
        expect(visibleChecks(tester), 0);
        expect(
          find.text(
            accepted
                ? 'Accepted · delivery unconfirmed'
                : 'Delivery unconfirmed',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'non-demo owner fixture cannot display demo recipient checks even with same demo repository',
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
      await send(tester, 'Owner fixture');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(status(tester).kind, OutgoingStatusKind.unknown);
      expect(status(tester).synthetic, isFalse);
      expect(visibleChecks(tester), 0);
      expect(find.text('Delivery unconfirmed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'demo receipt state stays exact chat/session, PIN lock masks and signout clears',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester, pin: true);
      await send(tester, 'Personal receipt');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(visibleChecks(tester), 2);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceToggle:demo-project-library');
      await tap(tester, 'workspaceChat:demo-library-reading');
      expect(mark(), findsNothing);
      expect(find.text('Personal receipt'), findsNothing);
      await send(tester, 'Project receipt');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(visibleChecks(tester), 2);
      await tap(tester, 'workspaceOpen');
      await tap(tester, 'workspaceChat:demo-personal');
      expect(find.text('Project receipt'), findsNothing);
      expect(find.text('Personal receipt'), findsOneWidget);
      expect(visibleChecks(tester), 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(key('authPin'), findsOneWidget);
      expect(mark(), findsNothing);
      await tester.enterText(key('authPin'), '123456');
      await tap(tester, 'authPinSubmit');
      await tap(tester, 'nav:chat');
      expect(find.text('Personal receipt'), findsOneWidget);
      expect(visibleChecks(tester), 2);
      await tap(tester, 'nav:profile');
      await tap(tester, 'authProfileSignOut');
      expect(mark(), findsNothing);
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      expect(mark(), findsNothing);
      expect(find.text('Personal receipt'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
