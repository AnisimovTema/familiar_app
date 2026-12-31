import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/shared/presentation/glass_navigation.dart';
import 'package:familiar/shared/presentation/familiar_editorial.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workspace_widget_test.dart' show size, tap, submit;

Future<void> enter(WidgetTester tester) async {
  await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
  await tester.pumpAndSettle();
  await tap(tester, 'authDemoEntry');
  await tap(tester, 'authSkipDemoPin');
}

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
}

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'measured semantic color pairs pass 4.5:1 ${dark ? 'dark' : 'light'}',
      (tester) async {
        size(tester, const Size(390, 844));
        tester.binding.platformDispatcher.platformBrightnessTestValue = dark
            ? Brightness.dark
            : Brightness.light;
        addTearDown(
          tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
        );
        await enter(tester);
        final scheme = Theme.of(
          tester.element(find.byKey(const Key('nav:chat'))),
        ).colorScheme;
        final palette = FamiliarEditorialTheme.of(
          tester.element(find.byKey(const Key('nav:chat'))),
        );
        final panel = palette.surface;
        expect(scheme.primary, palette.accent);
        expect(scheme.secondaryContainer, palette.selection);
        expect(scheme.onSurface, palette.primary);
        expect(scheme.onSurfaceVariant, palette.secondary);
        final pairs = [
          ('body/panel', scheme.onSurface, panel),
          ('secondary/panel', scheme.onSurfaceVariant, panel),
          ('action/surface', scheme.primary, scheme.surface),
          ('CTA', scheme.onPrimary, scheme.primary),
          ('selection', scheme.onSecondaryContainer, scheme.secondaryContainer),
          ('accent/selection', palette.accent, palette.selection),
          ('error', scheme.onError, scheme.error),
          ('error container', scheme.onErrorContainer, scheme.errorContainer),
        ];
        for (final p in pairs) {
          final ratio = contrast(p.$2, p.$3);
          debugPrint(
            '${dark ? 'dark' : 'light'} ${p.$1}: ${ratio.toStringAsFixed(2)}:1',
          );
          expect(ratio, greaterThanOrEqualTo(4.5), reason: p.$1);
        }
      },
    );
  }
  testWidgets(
    'large text and reduced motion preserve accessible compact shell',
    (tester) async {
      size(tester, const Size(320, 640));
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.localesTestValue = const [Locale('ru')];
      dispatcher.textScaleFactorTestValue = 2;
      dispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(
            disableAnimations: true,
            reduceMotion: true,
            highContrast: true,
          );
      addTearDown(dispatcher.clearLocalesTestValue);
      addTearDown(dispatcher.clearTextScaleFactorTestValue);
      addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
      final semantics = tester.ensureSemantics();
      await enter(tester);
      for (final id in ['home', 'chat', 'profile']) {
        await tap(tester, 'nav:$id');
        expect(tester.takeException(), isNull, reason: id);
        final rect = tester.getSize(find.byKey(Key('nav:$id')));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.width, greaterThanOrEqualTo(48));
      }
      expect(
        find.descendant(
          of: find.byType(GlassNavigation),
          matching: find.bySemanticsLabel('Главная'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(GlassNavigation),
          matching: find.bySemanticsLabel('Чат'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(GlassNavigation),
          matching: find.bySemanticsLabel('Профиль'),
        ),
        findsOneWidget,
      );
      final animated = find.descendant(
        of: find.byType(GlassNavigation),
        matching: find.byType(AnimatedContainer),
      );
      for (final a in tester.widgetList<AnimatedContainer>(animated)) {
        expect(a.duration, Duration.zero);
      }
      semantics.dispose();
    },
  );
  testWidgets(
    'short 150% chat scrolls and preserves compose and drawer access',
    (tester) async {
      size(tester, const Size(320, 640));
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.localesTestValue = const [Locale('ru')];
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      dispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(dispatcher.clearLocalesTestValue);
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      addTearDown(dispatcher.clearTextScaleFactorTestValue);
      await enter(tester);
      expect(tester.takeException(), isNull);
      await submit(tester, 'Синтетическое сообщение');
      expect(find.text('Синтетическое сообщение'), findsOneWidget);
      await tap(tester, 'workspaceOpen');
      expect(
        find.byKey(const Key('workspaceProject:demo-project-library')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('rail reflow preserves chat messages and navigation key focus', (
    tester,
  ) async {
    size(tester, const Size(390, 844));
    await enter(tester);
    await submit(tester, 'Reflow sample');
    expect(find.text('Reflow sample'), findsOneWidget);
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpAndSettle();
    expect(
      tester.widget<GlassNavigation>(find.byType(GlassNavigation)).axis,
      Axis.vertical,
    );
    expect(find.text('Reflow sample'), findsOneWidget);
    await tap(tester, 'nav:home');
    await tap(tester, 'nav:chat');
    expect(find.text('Reflow sample'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      tester.widget<GlassNavigation>(find.byType(GlassNavigation)).axis,
      Axis.horizontal,
    );
    expect(find.text('Reflow sample'), findsOneWidget);
    final nav = find.byType(GlassNavigation);
    bool focusBorder = false;
    for (var i = 0; i < 20; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final boxes = tester.widgetList<AnimatedContainer>(
        find.descendant(of: nav, matching: find.byType(AnimatedContainer)),
      );
      if (boxes.any(
        (w) =>
            (w.decoration as BoxDecoration).border!.top.color !=
            Colors.transparent,
      )) {
        focusBorder = true;
        break;
      }
    }
    expect(
      focusBorder,
      isTrue,
      reason: 'keyboard navigation should reveal the explicit focus outline',
    );
    expect(tester.takeException(), isNull);
  });
}
