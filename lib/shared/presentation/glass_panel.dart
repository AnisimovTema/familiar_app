import 'dart:ui';

import 'package:flutter/material.dart';

/// Shared translucent surface. Blur is optional because many stacked blur
/// filters in a long feed are expensive; the gradient still shows through.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
    this.blur = false,
    this.shadow = true,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool blur;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final borderRadius = BorderRadius.circular(radius);
    final surface = dark ? const Color(0xFF35303B) : const Color(0xFFFFFCF8);
    final edge = highContrast
        ? theme.colorScheme.outline
        : Colors.white.withValues(alpha: dark ? .16 : .85);
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(color: edge),
        color: surface.withValues(alpha: highContrast ? 1 : .80),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? .15 : .045),
                  offset: const Offset(0, 5),
                  blurRadius: 16,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: blur && !highContrast
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: panel,
              )
            : panel,
      ),
    );
  }
}
