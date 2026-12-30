import 'dart:math' as math;

import 'package:familiar/shared/presentation/familiar_editorial.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final values = [a.computeLuminance(), b.computeLuminance()];
  return (math.max(values[0], values[1]) + .05) /
      (math.min(values[0], values[1]) + .05);
}

void main() {
  test('editorial text roles remain readable across exact canvas, surface and selected fill', () {
    expect(FamiliarEditorialTheme.darkCanvasStops, const [
      Color(0xFF22202A),
      Color(0xFF312635),
      Color(0xFF232832),
    ]);
    expect(FamiliarEditorialTheme.lightCanvasStops, const [
      Color(0xFFFFF8EE),
      Color(0xFFF3F4ED),
      Color(0xFFE9EFF1),
    ]);
    for (final brightness in Brightness.values) {
      final p = FamiliarEditorialTheme.forBrightness(brightness);
      final backgrounds = [
        p.surface,
        p.selection,
        ...(brightness == Brightness.dark
            ? FamiliarEditorialTheme.darkCanvasStops
            : FamiliarEditorialTheme.lightCanvasStops),
      ];
      for (final text in [p.primary, p.secondary, p.meta, p.accent]) {
        for (final background in backgrounds) {
          expect(
            contrast(text, background),
            greaterThanOrEqualTo(4.5),
            reason: '$brightness $text over $background',
          );
        }
      }
    }
  });
  test('teal selected/action foreground and error tokens stay legible', () {
    for (final brightness in Brightness.values) {
      final p = FamiliarEditorialTheme.forBrightness(brightness);
      final scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF4C8178),
        brightness: brightness,
      );
      expect(contrast(p.accent, p.selection), greaterThanOrEqualTo(4.5));
      expect(contrast(p.surface, p.accent), greaterThanOrEqualTo(4.5));
      expect(
        contrast(scheme.primary, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(scheme.onPrimary, scheme.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(contrast(scheme.onError, scheme.error), greaterThanOrEqualTo(4.5));
      expect(
        contrast(scheme.onErrorContainer, scheme.errorContainer),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
  testWidgets(
    'large-text editorial choice expands and retains accessible hit target and selected state',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      var pressed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 280,
                child: FamiliarEditorialChoice(
                  key: const Key('choice'),
                  label: 'Long selected mode',
                  subtitle: 'Readable explanation at large text scale',
                  selected: true,
                  onSelected: (_) => pressed++,
                ),
              ),
            ),
          ),
        ),
      );
      final choice = find.byKey(const Key('choice'));
      expect(tester.getSize(choice).height, greaterThanOrEqualTo(48));
      await tester.tap(choice);
      await tester.pump();
      expect(pressed, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
