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
    for (final brightness in Brightness.values) {
      final p = FamiliarEditorialTheme.forBrightness(brightness);
      final backgrounds = [
        p.surface,
        p.selection,
        ...(brightness == Brightness.dark
            ? [
                const Color(0xFF22202A),
                const Color(0xFF312635),
                const Color(0xFF232832),
              ]
            : [
                const Color(0xFFFFF8EE),
                const Color(0xFFFFEEF2),
                const Color(0xFFE9E9F7),
              ]),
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
