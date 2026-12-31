# Typed asset references

Familiar uses FlutterGen to generate the typed asset catalog from the assets
declared in `pubspec.yaml`. The catalog is committed at
`lib/gen/assets.gen.dart`; do not edit it manually.

When an approved asset is added, removed, or renamed, run with the project's
FVM-pinned Flutter 3.47.5 / Dart 3.13.4 toolchain:

```sh
fvm flutter pub get --enforce-lockfile
fvm dart run build_runner build
fvm flutter analyze --no-pub
fvm flutter test --no-pub test/familiar_icon_test.dart
```

Commit the generated catalog together with the asset/configuration change.
For a fresh reproducibility check with the pinned lockfile:

```sh
fvm flutter pub get --offline --enforce-lockfile
fvm dart run build_runner clean
fvm dart run build_runner build
git diff --exit-code -- lib/gen/assets.gen.dart pubspec.lock
```

Use `Assets.icons.<name>` for SVG references. `FamiliarGlyph` holds the
semantic mapping from existing UI glyph names to generated assets, and
`FamiliarIcon` applies the inherited size, tint and semantics through the
generated SVG renderer. Keep an existing explicit Material fallback when
there is no approved matching SVG; do not introduce an unreviewed graphic.
The icon tests check agreement between the generated catalog, bundled assets
and semantic mappings, and decode each approved SVG to nonempty pixels.
