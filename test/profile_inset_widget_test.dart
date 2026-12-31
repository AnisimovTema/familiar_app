import 'package:familiar/shared/presentation/familiar_editorial.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'appearance_widget_test.dart' show key, tap, viewport, start;

void main() {
  for (final (size, scale, locale) in [
    (const Size(390, 844), 1.0, const Locale('en')),
    (const Size(320, 640), 2.0, const Locale('ru')),
    (const Size(820, 900), 1.5, const Locale('ru')),
  ]) {
    testWidgets('grouped profile reachable at ${size.width}, scale $scale', (
      t,
    ) async {
      viewport(t, size);
      final d = t.platformDispatcher;
      d.localesTestValue = [locale];
      d.textScaleFactorTestValue = scale;
      addTearDown(d.clearLocalesTestValue);
      addTearDown(d.clearTextScaleFactorTestValue);
      await start(t);
      await tap(t, 'nav:profile');
      final group = find.byType(FamiliarInsetGroup);
      final files = key('profileFiles');
      final organizer = key('profileOrganizer');
      final settings = key('profileRuntimeSettings');
      expect(find.ancestor(of: files, matching: group), findsOneWidget);
      expect(find.ancestor(of: organizer, matching: group), findsOneWidget);
      expect(find.ancestor(of: settings, matching: group), findsOneWidget);
      expect(
        find.ancestor(of: key('appearance:dark'), matching: group),
        findsOneWidget,
      );
      for (final name in [
        'appearance:dark',
        'profileRuntimeSettings',
        'profileFiles',
        'profileOrganizer',
        'profileSchedule',
        'profileMemory',
        'profilePlugins',
        'profileCredits',
        'authProfileSignOut',
      ]) {
        await t.ensureVisible(key(name));
        await t.pumpAndSettle();
        expect(
          t.getSize(key(name)).height,
          greaterThanOrEqualTo(48),
          reason: name,
        );
        expect(key(name).hitTestable(), findsOneWidget, reason: name);
      }
      await tap(t, 'appearance:dark');
      expect(
        t.widget<FamiliarEditorialChoice>(key('appearance:dark')).selected,
        isTrue,
      );
      await tap(t, 'appearance:light');
      expect(
        t.widget<FamiliarEditorialChoice>(key('appearance:light')).selected,
        isTrue,
      );
      expect(t.takeException(), isNull);
    });
  }
}
