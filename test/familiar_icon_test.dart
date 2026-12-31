import 'dart:ui' as ui;

import 'package:familiar/gen/assets.gen.dart';
import 'package:familiar/shared/presentation/familiar_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'only mapped SVG assets are bundled and all decode to actual pixels',
    () async {
      final mapped = FamiliarGlyph.values
          .map((glyph) => glyph.assetPath)
          .nonNulls
          .toSet();
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final bundled = manifest
          .listAssets()
          .where((path) => path.startsWith('assets/icons/'))
          .toSet();
      final generated = Assets.icons.values.map((icon) => icon.path).toSet();
      expect(generated, hasLength(51));
      expect(bundled, generated);
      expect(mapped, generated);
      for (final glyph in FamiliarGlyph.values) {
        expect(
          glyph.asset == null,
          glyph.materialFallback != null,
          reason: glyph.name,
        );
      }

      for (final path in mapped) {
        final picture = await vg.loadPicture(SvgAssetLoader(path), null);
        expect(picture.size.width, greaterThan(0), reason: path);
        expect(picture.size.height, greaterThan(0), reason: path);
        final image = await picture.picture.toImage(
          picture.size.width.ceil(),
          picture.size.height.ceil(),
        );
        final pixels = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final bytes = pixels.buffer.asUint8List();
        expect(
          [
            for (var index = 3; index < bytes.length; index += 4)
              if (bytes[index] > 0) index,
          ],
          isNotEmpty,
          reason: 'Blank vector: $path',
        );
        image.dispose();
        picture.picture.dispose();
      }
    },
  );

  testWidgets(
    'SVG size and inherited tint track both themes; status labels are preserved',
    (tester) async {
      final semantics = tester.ensureSemantics();

      for (final tone in [Colors.black, Colors.white]) {
        await tester.pumpWidget(
          MaterialApp(
            home: IconTheme(
              data: IconThemeData(size: 20, color: tone, opacity: .8),
              child: const Center(
                child: SizedBox.square(
                  dimension: 48,
                  child: FamiliarIcon(
                    FamiliarGlyph.check,
                    semanticLabel: 'Complete',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final vector = tester.widget<SvgPicture>(find.byType(SvgPicture));
        expect(vector.width, 20);
        expect(vector.height, 20);
        expect(tester.getSize(find.byType(SvgPicture)), const Size(20, 20));
        expect(tester.getSize(find.byType(FamiliarIcon)), const Size(48, 48));
        expect(
          vector.colorFilter,
          ColorFilter.mode(tone.withValues(alpha: .8), BlendMode.srcIn),
        );
        expect(find.bySemanticsLabel('Complete'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      semantics.dispose();
    },
  );

  testWidgets(
    'unmatched explicit fallback retains original Material glyph semantics',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FamiliarIcon(
            FamiliarGlyph.menu,
            semanticLabel: 'Menu',
            size: 20,
          ),
        ),
      );
      expect(find.byIcon(Icons.menu), findsOneWidget);
      expect(find.byType(SvgPicture), findsNothing);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.menu)).semanticLabel,
        'Menu',
      );
    },
  );
}
