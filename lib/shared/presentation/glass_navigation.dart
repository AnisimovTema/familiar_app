import 'package:familiar/shared/presentation/familiar_icon.dart';
import 'familiar_controls.dart';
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
  final FamiliarGlyph icon;
  final FamiliarGlyph selectedIcon;
  final String label;
}

/// One deliberate glass overlay: bottom bar on compact screens, rail when
/// space permits. This is a dependency-free approximation, not native Liquid Glass.
class GlassNavigation extends StatelessWidget {
  const GlassNavigation({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.axis = Axis.horizontal,
    super.key,
  });
  final List<GlassDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final contrast = MediaQuery.highContrastOf(context);
    final rail = axis == Axis.vertical;
    final radius = BorderRadius.circular(rail ? 26 : 30);
    final glassColor = dark ? const Color(0xFF35303B) : const Color(0xFFFFFAF7);
    final tabs = List<Widget>.generate(destinations.length, (index) {
      final tab = _GlassTab(
        key: Key('nav:${destinations[index].id}'),
        destination: destinations[index],
        selected: index == selectedIndex,
        onTap: () {
          if (index == selectedIndex) return;
          HapticFeedback.selectionClick();
          onSelected(index);
        },
      );
      return rail ? tab : Expanded(child: tab);
    });
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: glassColor.withValues(alpha: contrast ? 1 : .90),
        borderRadius: radius,
        border: Border.all(
          color: contrast
              ? scheme.outline
              : scheme.outlineVariant.withValues(alpha: .72),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Material(
          type: MaterialType.transparency,
          child: Flex(
            direction: axis,
            mainAxisSize: rail ? MainAxisSize.min : MainAxisSize.max,
            children: tabs,
          ),
        ),
      ),
    );
    return Center(
      heightFactor: rail ? null : 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: rail ? 100 : 360),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? .2 : .08),
                blurRadius: 18,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: contrast
                ? surface
                : BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: surface,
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
    required this.onTap,
    super.key,
  });
  final GlassDestination destination;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurfaceVariant;
    return FamiliarPressable(
      onPressed: onTap,
      tooltip: destination.label,
      selected: selected,
      fill: selected ? scheme.secondaryContainer : Colors.transparent,
      foreground: foreground,
      radius: 22,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
      minimumSize: const Size(48, 52),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FamiliarIcon(
            selected ? destination.selectedIcon : destination.icon,
            color: foreground,
            size: 23,
          ),
          const SizedBox(height: 2),
          Text(
            destination.label,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}
