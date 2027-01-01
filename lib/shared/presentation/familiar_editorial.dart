import 'package:flutter/material.dart';

import 'familiar_controls.dart';
import 'familiar_icon.dart';

/// Semantic palette for deliberately migrated surfaces. Existing screens keep
/// their old presentation until reviewed individually; this is not a blanket
/// Card restyle. Canvas colors share a single source; SVG assets are unchanged.
@immutable
class FamiliarEditorialTheme extends ThemeExtension<FamiliarEditorialTheme> {
  static const Color brandSeed = Color(0xFF444B52);
  static const Color darkFoundationSurface = Color(0xFF222324);
  static const Color darkCardSurface = Color(0xFF2D2E2F);
  static const Color darkContentSurface = Color(0xFF333435);
  static const Color lightFoundationSurface = Color(0xFFF8F8F8);
  static const Color lightContentSurface = Color(0xFFFDFDFD);
  static const Color lightCardSurface = Color(0xFFFFFFFF);
  static const Color lightContainerSurface = Color(0xFFF1F1F1);
  static const Color lightContainerHighSurface = Color(0xFFE3E4E6);
  static const List<Color> darkCanvasStops = [
    Color(0xFF242526),
    Color(0xFF2E2E2F),
    Color(0xFF26282A),
  ];
  static const List<Color> lightCanvasStops = [
    Color(0xFFF8F8F8),
    Color(0xFFF1F1F1),
    Color(0xFFEAEBED),
  ];

  const FamiliarEditorialTheme({
    required this.surface,
    required this.primary,
    required this.secondary,
    required this.meta,
    required this.accent,
    required this.selection,
    required this.divider,
  });
  final Color surface, primary, secondary, meta, accent, selection, divider;
  factory FamiliarEditorialTheme.forBrightness(Brightness brightness) =>
      brightness == Brightness.dark
      ? const FamiliarEditorialTheme(
          surface: darkContentSurface,
          primary: Color(0xFFEFF0F1),
          secondary: Color(0xFFC3C5C6),
          meta: Color(0xFFB8BABC),
          accent: Color(0xFFDFE2E5),
          selection: Color(0xFF3A4045),
          divider: Color(0xFF4C4E50),
        )
      : const FamiliarEditorialTheme(
          surface: lightContentSurface,
          primary: Color(0xFF26292B),
          secondary: Color(0xFF55585B),
          meta: Color(0xFF5E6164),
          accent: Color(0xFF444B52),
          selection: Color(0xFFE2E5E8),
          divider: Color(0xFFD6D8DA),
        );
  static FamiliarEditorialTheme of(BuildContext context) =>
      Theme.of(context).extension<FamiliarEditorialTheme>() ??
      FamiliarEditorialTheme.forBrightness(Theme.of(context).brightness);
  @override
  FamiliarEditorialTheme copyWith({
    Color? surface,
    Color? primary,
    Color? secondary,
    Color? meta,
    Color? accent,
    Color? selection,
    Color? divider,
  }) => FamiliarEditorialTheme(
    surface: surface ?? this.surface,
    primary: primary ?? this.primary,
    secondary: secondary ?? this.secondary,
    meta: meta ?? this.meta,
    accent: accent ?? this.accent,
    selection: selection ?? this.selection,
    divider: divider ?? this.divider,
  );
  @override
  FamiliarEditorialTheme lerp(
    covariant FamiliarEditorialTheme? other,
    double t,
  ) => other == null
      ? this
      : FamiliarEditorialTheme(
          surface: Color.lerp(surface, other.surface, t)!,
          primary: Color.lerp(primary, other.primary, t)!,
          secondary: Color.lerp(secondary, other.secondary, t)!,
          meta: Color.lerp(meta, other.meta, t)!,
          accent: Color.lerp(accent, other.accent, t)!,
          selection: Color.lerp(selection, other.selection, t)!,
          divider: Color.lerp(divider, other.divider, t)!,
        );
}

/// Text keeps the platform font and text scaling, with explicit semantic roles.
abstract final class FamiliarEditorialType {
  static TextStyle page(BuildContext c) =>
      Theme.of(c).textTheme.headlineSmall!.copyWith(
        fontSize: 28,
        height: 1.18,
        fontWeight: FontWeight.w600,
        letterSpacing: -.35,
        color: FamiliarEditorialTheme.of(c).primary,
      );
  static TextStyle detail(BuildContext c) =>
      Theme.of(c).textTheme.titleLarge!.copyWith(
        fontSize: 22,
        height: 1.23,
        fontWeight: FontWeight.w600,
        letterSpacing: -.2,
        color: FamiliarEditorialTheme.of(c).primary,
      );
  static TextStyle section(BuildContext c) =>
      Theme.of(c).textTheme.titleMedium!.copyWith(
        fontSize: 17,
        height: 1.30,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        color: FamiliarEditorialTheme.of(c).primary,
      );
  static TextStyle item(BuildContext c) =>
      Theme.of(c).textTheme.bodyLarge!.copyWith(
        fontSize: 16,
        height: 1.35,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
        color: FamiliarEditorialTheme.of(c).primary,
      );
  static TextStyle body(BuildContext c) =>
      Theme.of(c).textTheme.bodyMedium!.copyWith(
        fontSize: 16,
        height: 1.4,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        color: FamiliarEditorialTheme.of(c).primary,
      );
  static TextStyle secondary(BuildContext c) =>
      Theme.of(c).textTheme.bodySmall!.copyWith(
        fontSize: 14,
        height: 1.4,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        color: FamiliarEditorialTheme.of(c).secondary,
      );
  static TextStyle meta(BuildContext c) =>
      Theme.of(c).textTheme.bodySmall!.copyWith(
        fontSize: 13,
        height: 1.35,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        color: FamiliarEditorialTheme.of(c).meta,
      );
}

class FamiliarSectionHeading extends StatelessWidget {
  const FamiliarSectionHeading(this.title, {this.trailing, super.key});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: FamiliarEditorialType.section(context)),
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: 8), trailing!],
    ],
  );
}

/// One featured or grouped surface. Only high contrast requires a visible edge.
class FamiliarEditorialSurface extends StatelessWidget {
  const FamiliarEditorialSurface({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
    super.key,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: FamiliarEditorialTheme.of(context).surface,
      borderRadius: BorderRadius.circular(radius),
      border: MediaQuery.highContrastOf(context)
          ? Border.all(color: Theme.of(context).colorScheme.outline)
          : null,
    ),
    child: Padding(padding: padding, child: child),
  );
}

class FamiliarEditorialDivider extends StatelessWidget {
  const FamiliarEditorialDivider({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: SizedBox(
      height: 1,
      child: ColoredBox(
        color: MediaQuery.highContrastOf(context)
            ? Theme.of(context).colorScheme.outline
            : FamiliarEditorialTheme.of(context).divider,
      ),
    ),
  );
}

/// Shared selected-state control with visible check, clear text hierarchy,
/// ≥48dp target and existing Familiar keyboard/focus/semantics behavior.
class FamiliarEditorialChoice extends StatelessWidget {
  const FamiliarEditorialChoice({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.subtitle,
    super.key,
  });
  final String label;
  final String? subtitle;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  @override
  Widget build(BuildContext context) {
    final p = FamiliarEditorialTheme.of(context);
    final high = MediaQuery.highContrastOf(context);
    final compact = subtitle == null;
    final enabled = onSelected != null;
    final textStyle =
        (compact
                ? FamiliarEditorialType.secondary(context)
                : FamiliarEditorialType.item(context))
            .copyWith(
              fontWeight: compact ? FontWeight.w500 : FontWeight.w600,
              color: selected
                  ? p.primary
                  : enabled
                  ? p.primary
                  : p.secondary,
            );
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(label, style: textStyle)),
        if (selected) ...[
          const SizedBox(width: 6),
          FamiliarIcon(
            FamiliarGlyph.check,
            size: compact ? 15 : 18,
            color: p.accent,
          ),
        ],
      ],
    );
    return FamiliarPressable(
      onPressed: onSelected == null ? null : () => onSelected!(!selected),
      selected: selected,
      fill: selected ? p.selection : Colors.transparent,
      edge: high ? Theme.of(context).colorScheme.outline : null,
      radius: 14,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 10 : 12,
      ),
      minimumSize: Size(48, compact ? 48 : 82),
      inheritTextStyle: true,
      child: compact
          ? Center(child: heading)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const SizedBox(height: 5),
                Text(
                  subtitle!,
                  style: FamiliarEditorialType.secondary(context),
                ),
              ],
            ),
    );
  }
}

/// Settings-style inset group: one shared surface, not a series of cards.
/// Explicit separators belong between actual rows (including conditional rows).
class FamiliarInsetGroup extends StatelessWidget {
  const FamiliarInsetGroup({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FamiliarEditorialSurface(
    padding: EdgeInsets.zero,
    radius: 24,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// Hairline aligned to the row text, rather than touching the group edges.
class FamiliarInsetSeparator extends StatelessWidget {
  const FamiliarInsetSeparator({this.leadingInset = 16, super.key});
  final double leadingInset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(start: leadingInset, end: 16),
    child: ColoredBox(
      color: MediaQuery.highContrastOf(context)
          ? Theme.of(context).colorScheme.outline
          : FamiliarEditorialTheme.of(context).divider,
      child: const SizedBox(height: 1),
    ),
  );
}

/// Neutral settings glyph tile reusing the supplied vector catalog.
class FamiliarSettingsGlyph extends StatelessWidget {
  const FamiliarSettingsGlyph(this.glyph, {super.key});
  final FamiliarGlyph glyph;

  @override
  Widget build(BuildContext context) {
    final palette = FamiliarEditorialTheme.of(context);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.selection,
          borderRadius: BorderRadius.circular(9),
        ),
        child: SizedBox.square(
          dimension: 32,
          child: Center(
            child: FamiliarIcon(glyph, color: palette.accent, size: 20),
          ),
        ),
      ),
    );
  }
}
