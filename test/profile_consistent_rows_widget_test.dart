import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:familiar/shared/presentation/familiar_editorial.dart';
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
      'tools match protection row rhythm with original glyphs at ${size.width}, $scale',
      (t) async {
        viewport(t, size);
        final d = t.platformDispatcher;
        d.localesTestValue = [locale];
        d.textScaleFactorTestValue = scale;
        addTearDown(d.clearLocalesTestValue);
        addTearDown(d.clearTextScaleFactorTestValue);
        await start(t);
        await tap(t, 'nav:profile');
        final reference = key('authSetPin');
        final protectionStatus = find.widgetWithText(
          FamiliarTile,
          locale.languageCode == 'ru' ? 'Защита приложения' : 'App protection',
        );
        await t.ensureVisible(protectionStatus);
        await t.pumpAndSettle();
        final ref = t.widget<FamiliarTile>(protectionStatus);
        expect(ref.leading, isA<FamiliarIcon>());
        final referenceIcon = ref.leading! as FamiliarIcon;
        expect(referenceIcon.glyph, FamiliarGlyph.lockOutline);
        expect(referenceIcon.size, 22);
        final inset = t.getTopLeft(find.byWidget(ref.title)).dx;
        final leadingInset = t.getTopLeft(find.byWidget(referenceIcon)).dx;
        // Actions without an icon keep their natural text inset; never a
        // dummy leading spacer or an awkward empty icon column.
        expect(t.widget<FamiliarTile>(reference).leading, isNull);
        final group = find.byType(FamiliarInsetGroup);
        final toolsGroup = find.ancestor(
          of: key('profileFiles'),
          matching: group,
        );
        expect(toolsGroup, findsOneWidget);
        final dividers = find.descendant(
          of: toolsGroup,
          matching: find.byType(FamiliarInsetSeparator),
        );
        expect(dividers, findsOneWidget);
        for (final divider in t.widgetList<FamiliarInsetSeparator>(dividers)) {
          expect(divider.leadingInset, 16);
        }
        for (final entry in {
          'profileFiles': FamiliarGlyph.folderOutlined,
          'profileOrganizer': FamiliarGlyph.checklistRtl,
          'profileSchedule': FamiliarGlyph.eventNoteOutlined,
          'profileMemory': FamiliarGlyph.psychologyOutlined,
          'profilePlugins': FamiliarGlyph.hubOutlined,
        }.entries) {
          final row = key(entry.key);
          await t.ensureVisible(row);
          await t.pumpAndSettle();
          final tile = t.widget<FamiliarTile>(row);
          expect(tile.leading, isA<FamiliarIcon>());
          final icon = tile.leading! as FamiliarIcon;
          expect(icon.glyph, entry.value);
          expect(icon.size, 22);
          // Interactive rows retain the existing 1dp pressable focus border;
          // the static status row has no hit interaction or border.
          expect(
            t.getTopLeft(find.byWidget(icon)).dx,
            closeTo(leadingInset + 1, .1),
          );
          expect(tile.contentPadding, ref.contentPadding);
          expect(
            t.getTopLeft(find.byWidget(tile.title)).dx,
            closeTo(inset + 1, .1),
          );
          expect(t.getSize(row).height, greaterThanOrEqualTo(48));
          expect(row.hitTestable(), findsOneWidget);
          expect(tile.onTap, isNotNull);
          expect(tile.trailing, isA<FamiliarIcon>());
          expect(
            (tile.trailing! as FamiliarIcon).glyph,
            FamiliarGlyph.chevronRight,
          );
        }
        final protectionGroup = find.ancestor(of: reference, matching: group);
        expect(
          find.descendant(
            of: protectionGroup,
            matching: find.byType(FamiliarInsetSeparator),
          ),
          findsNWidgets(2),
        );
        // One identity boundary, one settings boundary, one tools boundary,
        // two protection boundaries. No grid of lines.
        expect(find.byType(FamiliarInsetSeparator), findsNWidgets(5));
        expect(t.takeException(), isNull);
      },
    );
  }
}
