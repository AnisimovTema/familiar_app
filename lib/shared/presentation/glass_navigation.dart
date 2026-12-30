import 'package:familiar/shared/presentation/familiar_icon.dart';

import 'familiar_controls.dart';
import 'familiar_editorial.dart';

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
    final radius = BorderRadius.circular(rail ? 24 : 28);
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
        padding: const EdgeInsets.all(4),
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
        constraints: BoxConstraints(maxWidth: rail ? 60 : 248),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? .2 : .08),
                blurRadius: 10,
                offset: const Offset(0, 3),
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
    final palette = FamiliarEditorialTheme.of(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final foreground = selected ? palette.accent : palette.secondary;
    return FamiliarPressable(
      onPressed: onTap,
      tooltip: destination.label,
      selected: selected,
      fill: selected ? palette.selection : Colors.transparent,
      foreground: foreground,
      edge: selected && highContrast
          ? Theme.of(context).colorScheme.outline
          : null,
      radius: 22,
      padding: const EdgeInsets.all(8),
      minimumSize: const Size(48, 48),
      child: Center(
        child: FamiliarIcon(
          selected ? destination.selectedIcon : destination.icon,
          color: foreground,
          size: 25,
        ),
      ),
    );
  }
}
