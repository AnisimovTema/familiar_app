import 'package:familiar/shared/presentation/familiar_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'appearance_widget_test.dart' show key, tap, viewport, start;

void main() {
  for (final (size, scale, locale) in [
    (const Size(390, 844), 1.0, const Locale('en')),
    (const Size(320, 640), 2.0, const Locale('ru')),
    (const Size(820, 900), 1.5, const Locale('ru')),
  ]) {
    testWidgets(
      'toolbar exact chat context, actions and reachability at ${size.width}',
      (t) async {
        viewport(t, size);
        final d = t.platformDispatcher;
        d.localesTestValue = [locale];
        d.textScaleFactorTestValue = scale;
        addTearDown(d.clearLocalesTestValue);
        addTearDown(d.clearTextScaleFactorTestValue);
        await start(t);
        await tap(t, 'nav:chat');
        final title = key('chatToolbarTitle');
        final toolbar = key('chatToolbar');
        final open = key('workspaceOpen');
        final demo = key('chatDemoTools');
        final labels = t.ensureSemantics();
        await t.ensureVisible(title);
        await t.pumpAndSettle();
        expect(t.getCenter(title).dx, closeTo(t.getCenter(toolbar).dx, 1));
        for (final control in [open, demo]) {
          expect(t.getSize(control).width, greaterThanOrEqualTo(48));
          expect(t.getSize(control).height, greaterThanOrEqualTo(48));
          expect(control.hitTestable(), findsOneWidget);
        }
        expect(
          find.descendant(
            of: open,
            matching: find.byWidgetPredicate(
              (w) => w is FamiliarIcon && w.glyph == FamiliarGlyph.list,
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            locale.languageCode == 'ru'
                ? 'Открыть список чатов'
                : 'Open conversations',
          ),
          findsOneWidget,
        );
        await tap(t, 'chatDemoTools');
        expect(key('demoProposal'), findsOneWidget);
        await tap(t, 'chatDemoTools');
        expect(key('demoProposal'), findsNothing);
        await tap(t, 'workspaceOpen');
        await tap(t, 'workspaceToggle:demo-project-library');
        await tap(t, 'workspaceChat:demo-library-reading');
        expect(key('activeChat:demo-library-reading'), findsOneWidget);
        final project = key('chatToolbarProject');
        await t.ensureVisible(project);
        await t.pumpAndSettle();
        expect(project.hitTestable(), findsOneWidget);
        expect(t.widget<Text>(project).maxLines, isNull);
        expect(t.widget<Text>(title).maxLines, isNull);
        await t.enterText(key('chatInput'), 'Unsent draft');
        await t.pump();
        await tap(t, 'chatDemoTools');
        expect(find.text('Unsent draft'), findsOneWidget);
        await tap(t, 'chatDemoTools');
        expect(find.text('Unsent draft'), findsOneWidget);
        await tap(t, 'nav:home');
        await tap(t, 'nav:chat');
        expect(key('activeChat:demo-library-reading'), findsOneWidget);
        expect(find.text('Unsent draft'), findsOneWidget);
        expect(t.takeException(), isNull);
        labels.dispose();
      },
    );
  }
}
