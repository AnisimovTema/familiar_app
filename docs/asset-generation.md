# Typed asset references

Familiar uses FlutterGen to generate the typed asset catalog from the assets
declared in `pubspec.yaml`. The catalog is committed at
`lib/gen/assets.gen.dart`; do not edit it manually.

When an approved asset is added, removed, or renamed, run with the project's
Flutter/Dart toolchain:

```sh
flutter pub get
dart run build_runner build
flutter analyze
flutter test test/familiar_icon_test.dart
```

Commit the generated catalog together with the asset/configuration change.
For a fresh reproducibility check with the pinned lockfile:

```sh
flutter pub get --offline --enforce-lockfile
dart run build_runner clean
dart run build_runner build
git diff --exit-code -- lib/gen/assets.gen.dart pubspec.lock
```

Use `Assets.icons.<name>` for SVG references. `FamiliarGlyph` holds the
semantic mapping from existing UI glyph names to generated assets, and
`FamiliarIcon` applies the inherited size, tint and semantics through the
generated SVG renderer. Keep an existing explicit Material fallback when
there is no approved matching SVG; do not introduce an unreviewed graphic.
The icon tests check agreement between the generated catalog, bundled assets
and semantic mappings, and decode each approved SVG to nonempty pixels.
