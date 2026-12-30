import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class GlassDestination {
  const GlassDestination({
    required this.id,
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final String id;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Replaceable rendering layer for Familiar's navigation. This dependency-free
/// fallback approximates frosted glass; it is not native iOS Liquid Glass.
class GlassNavigation extends StatelessWidget {
  const GlassNavigation({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<GlassDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final contrast = MediaQuery.highContrastOf(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final radius = BorderRadius.circular(32);
    final glassColor = dark ? const Color(0xFF35303B) : const Color(0xFFFFFAF7);
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? .2 : .08),
                blurRadius: 22,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: contrast ? 0 : 20,
                sigmaY: contrast ? 0 : 20,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: glassColor.withValues(alpha: contrast ? 1 : .82),
                  borderRadius: radius,
                  border: Border.all(
                    color: contrast
                        ? scheme.outline
                        : Colors.white.withValues(alpha: dark ? .13 : .85),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Row(
                      children: [
                        for (
                          var index = 0;
                          index < destinations.length;
                          index++
                        )
                          Expanded(
                            child: _GlassTab(
                              key: Key('nav:${destinations[index].id}'),
                              destination: destinations[index],
                              selected: index == selectedIndex,
                              duration: duration,
                              onTap: () {
                                if (index == selectedIndex) return;
                                HapticFeedback.selectionClick();
                                onSelected(index);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassTab extends StatelessWidget {
  const _GlassTab({
    required this.destination,
    required this.selected,
    required this.duration,
    required this.onTap,
    super.key,
  });

  final GlassDestination destination;
  final bool selected;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: destination.label,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(27),
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 52),
            decoration: BoxDecoration(
              color: selected ? scheme.secondaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(27),
            ),
            alignment: Alignment.center,
            child: Icon(
              selected ? destination.selectedIcon : destination.icon,
              color: selected
                  ? scheme.onSecondaryContainer
                  : scheme.onSurfaceVariant,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}
