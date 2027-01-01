import 'dart:ui' show SemanticsAction, Tristate;

import 'package:familiar/features/diagnostics/domain/diagnostic_allowlists.dart';
import 'package:familiar/features/diagnostics/domain/diagnostics.dart';
import 'package:familiar/shared/presentation/familiar_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'appearance_widget_test.dart' show key, tap, viewport, start;

void main() {
  for (final (file, bounds) in [
    ('features/chat/presentation/chat_screen.dart', (1054, 85)),
    ('features/projects/presentation/workspace_screen.dart', (243, 92)),
  ]) {
    test('new exact frame limits deny excess $file', () {
      expect(safeFileBounds[file], bounds);
      expect(
        Diagnostics.frames(
          StackTrace.fromString(
            [
              '#0 payload (package:familiar/$file:987654:32109)',
              '#1 payload (package:familiar/$file:${bounds.$1 + 1}:1)',
              '#2 payload (package:familiar/$file:5:${bounds.$2 + 1})',
              '#3 payload (package:familiar/$file:0:1)',
              '#4 payload (package:familiar/$file:5:0)',
              '#5 payload (package:familiar/$file:5:2)',
            ].join('\n'),
          ),
        ),
        ['$file:5'],
      );
    });
  }
  for (final (size, locale, scale, contrast) in [
    (const Size(390, 844), const Locale('en'), 1.0, false),
    (const Size(320, 640), const Locale('ru'), 2.0, true),
  ]) {
    testWidgets('one actual disclosure action with state at ${size.width}', (
      t,
    ) async {
      viewport(t, size);
      final handle = t.ensureSemantics();
      try {
        final d = t.platformDispatcher;
        d.localesTestValue = [locale];
        d.textScaleFactorTestValue = scale;
        d.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
          highContrast: contrast,
        );
        addTearDown(d.clearLocalesTestValue);
        addTearDown(d.clearTextScaleFactorTestValue);
        addTearDown(d.clearAccessibilityFeaturesTestValue);
        await start(t);
        await tap(t, 'nav:chat');
        final ru = locale.languageCode == 'ru';
        final tools = find.bySemanticsLabel(
          ru ? 'Демо-инструменты' : 'Demo tools',
        );
        final open = find.bySemanticsLabel(
          ru ? 'Открыть список чатов' : 'Open conversations',
        );
        void state(bool expanded) {
          expect(tools, findsOneWidget);
          expect(open, findsOneWidget);
          for (final f in [tools, open]) {
            final data = t.getSemantics(f).getSemanticsData();
            expect(data.flagsCollection.isButton, true);
            expect(data.flagsCollection.isEnabled, Tristate.isTrue);
            expect(data.hasAction(SemanticsAction.tap), true);
          }
          expect(
            t.getSemantics(tools).getSemanticsData().flagsCollection.isExpanded,
            expanded ? Tristate.isTrue : Tristate.isFalse,
          );
          expect(
            t.getSemantics(open).getSemanticsData().flagsCollection.isExpanded,
            Tristate.none,
          );
          expect(key('demoProposal'), expanded ? findsOneWidget : findsNothing);
          expect(
            t.getSize(key('chatDemoTools')).height,
            greaterThanOrEqualTo(48),
          );
        }

        state(false);
        final owner = t.getSemantics(tools).owner!;
        owner.performAction(t.getSemantics(tools).id, SemanticsAction.tap);
        await t.pumpAndSettle();
        state(true);
        owner.performAction(t.getSemantics(tools).id, SemanticsAction.tap);
        await t.pumpAndSettle();
        state(false);
        // Pointer path stays independent from the semantic action.
        await tap(t, 'chatDemoTools');
        state(true);
        await tap(t, 'chatDemoTools');
        state(false);
        // Original custom pressable keyboard focus and real key shortcuts remain.
        final glyph = find.descendant(
          of: key('chatDemoTools'),
          matching: find.byType(FamiliarIcon),
        );
        Focus.of(t.element(glyph)).requestFocus();
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        state(true);
        await t.sendKeyEvent(LogicalKeyboardKey.space);
        await t.pumpAndSettle();
        state(false);
        owner.performAction(t.getSemantics(open).id, SemanticsAction.tap);
        await t.pumpAndSettle();
        expect(key('workspaceToggle:demo-project-library'), findsOneWidget);
        expect(t.takeException(), isNull);
      } finally {
        handle.dispose();
      }
    });
  }
}
