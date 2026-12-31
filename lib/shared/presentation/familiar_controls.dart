import 'package:familiar/shared/presentation/familiar_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The visible Familiar controls are composed from Flutter layout, painting,
/// gestures, focus and semantics. They do not wrap Material buttons or tiles.
/// Icon widgets are deliberately supplied by callers until the owner's set arrives.
enum FamiliarButtonKind { primary, tonal, outline, plain, icon }

class FamiliarPressable extends StatefulWidget {
  const FamiliarPressable({
    required this.child,
    required this.onPressed,
    this.fill = Colors.transparent,
    this.foreground,
    this.edge,
    this.radius = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    this.minimumSize = const Size(48, 48),
    this.tooltip,
    this.selected,
    this.toggled,
    this.checked,
    this.button = true,
    this.inheritTextStyle = false,
    super.key,
  });
  final Widget child;
  final VoidCallback? onPressed;
  final Color fill;
  final Color? foreground, edge;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Size minimumSize;
  final String? tooltip;
  final bool? selected, toggled, checked;
  final bool button, inheritTextStyle;
  @override
  State<FamiliarPressable> createState() => _FamiliarPressableState();
}

class _FamiliarPressableState extends State<FamiliarPressable> {
  bool _focus = false, _hover = false, _pressed = false;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = widget.onPressed != null;
    final foreground = enabled
        ? widget.foreground ?? scheme.onSurface
        : scheme.onSurface.withValues(alpha: .44);
    final overlay = enabled
        ? foreground.withValues(
            alpha: _pressed
                ? .12
                : _hover
                ? .07
                : 0,
          )
        : Colors.transparent;
    final fill = Color.alphaBlend(
      overlay,
      enabled
          ? widget.fill
          : widget.fill.withValues(alpha: widget.fill.a * .36),
    );
    final focus = enabled && _focus;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 120);
    Widget content = AnimatedContainer(
      duration: duration,
      curve: Curves.easeOut,
      constraints: BoxConstraints(
        minWidth: widget.minimumSize.width,
        minHeight: widget.minimumSize.height,
      ),
      padding: widget.padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(
          color: focus ? scheme.primary : widget.edge ?? Colors.transparent,
          width: focus ? 2 : 1,
        ),
      ),
      child: widget.inheritTextStyle
          ? widget.child
          : DefaultTextStyle.merge(
              style: theme.textTheme.labelLarge!.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
              ),
              child: IconTheme.merge(
                data: IconThemeData(color: foreground),
                child: widget.child,
              ),
            ),
    );
    content = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: widget.onPressed,
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      child: content,
    );
    content = FocusableActionDetector(
      enabled: enabled,
      mouseCursor: enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onShowFocusHighlight: (value) => setState(() => _focus = value),
      onShowHoverHighlight: (value) => setState(() => _hover = value),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      child: content,
    );
    if (widget.tooltip != null) {
      content = Tooltip(
        message: widget.tooltip!,
        excludeFromSemantics: true,
        child: content,
      );
    }
    return Semantics(
      container: true,
      button: widget.button,
      enabled: enabled,
      selected: widget.selected,
      toggled: widget.toggled,
      checked: widget.checked,
      label: widget.tooltip,
      onTap: widget.onPressed,
      excludeSemantics: widget.tooltip != null,
      child: content,
    );
  }
}

class _FamiliarLabel extends StatelessWidget {
  const _FamiliarLabel(this.icon, this.label);
  final Widget? icon;
  final Widget label;
  @override
  Widget build(BuildContext context) => icon == null
      ? label
      : Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon!,
            const SizedBox(width: 8),
            Flexible(child: label),
          ],
        );
}

class FamiliarButton extends StatelessWidget {
  const FamiliarButton({
    required this.kind,
    required this.onPressed,
    required this.child,
    this.icon,
    super.key,
  });
  final FamiliarButtonKind kind;
  final VoidCallback? onPressed;
  final Widget child;
  final Widget? icon;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color fill, Color fore, Color? edge) = switch (kind) {
      FamiliarButtonKind.primary => (scheme.primary, scheme.onPrimary, null),
      FamiliarButtonKind.tonal => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        null,
      ),
      FamiliarButtonKind.outline => (
        Colors.transparent,
        scheme.primary,
        scheme.outline,
      ),
      FamiliarButtonKind.plain ||
      FamiliarButtonKind.icon => (Colors.transparent, scheme.primary, null),
    };
    return FamiliarPressable(
      onPressed: onPressed,
      fill: fill,
      foreground: fore,
      edge: edge,
      padding: EdgeInsets.symmetric(
        horizontal: kind == FamiliarButtonKind.plain ? 10 : 16,
        vertical: 10,
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: _FamiliarLabel(icon, child),
      ),
    );
  }
}

class FamiliarFilledButton extends FamiliarButton {
  const FamiliarFilledButton({
    required super.child,
    required super.onPressed,
    super.key,
  }) : super(kind: FamiliarButtonKind.primary);
  const FamiliarFilledButton.tonal({
    required super.child,
    required super.onPressed,
    super.key,
  }) : super(kind: FamiliarButtonKind.tonal);
}

class FamiliarOutlinedButton extends FamiliarButton {
  const FamiliarOutlinedButton({
    required super.child,
    required super.onPressed,
    super.key,
  }) : super(kind: FamiliarButtonKind.outline);
  const FamiliarOutlinedButton.icon({
    required Widget label,
    required Widget icon,
    required super.onPressed,
    super.key,
  }) : super(kind: FamiliarButtonKind.outline, child: label, icon: icon);
}

class FamiliarTextButton extends FamiliarButton {
  const FamiliarTextButton({
    required super.child,
    required super.onPressed,
    super.key,
  }) : super(kind: FamiliarButtonKind.plain);
  const FamiliarTextButton.icon({
    required Widget label,
    required Widget icon,
    required super.onPressed,
    super.key,
  }) : super(kind: FamiliarButtonKind.plain, child: label, icon: icon);
}

class FamiliarIconButton extends StatelessWidget {
  const FamiliarIconButton({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    super.key,
  }) : filled = false;
  const FamiliarIconButton.filled({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    super.key,
  }) : filled = true;
  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FamiliarPressable(
      onPressed: onPressed,
      tooltip: tooltip,
      fill: filled ? scheme.primary : Colors.transparent,
      foreground: filled ? scheme.onPrimary : scheme.onSurfaceVariant,
      padding: const EdgeInsets.all(10),
      radius: filled ? 14 : 12,
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: IconTheme.merge(
          data: const IconThemeData(size: 24),
          child: icon,
        ),
      ),
    );
  }
}

/// Quiet, explicit panel; layout and appearance do not depend on CardTheme.
class FamiliarCard extends StatelessWidget {
  const FamiliarCard({
    required this.child,
    this.color,
    this.margin = const EdgeInsets.symmetric(vertical: 4),
    super.key,
  });
  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry margin;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color:
              color ??
              (dark
                  ? Theme.of(context).colorScheme.surfaceContainer
                  : Theme.of(context).colorScheme.surfaceContainerLowest),
          borderRadius: BorderRadius.circular(20),
        ),
        child: child,
      ),
    );
  }
}

/// A selectable row, not a Material ListTile. Nested trailing controls retain
/// their independent hit tests/semantics. No pointer affordance on static rows.
class FamiliarTile extends StatelessWidget {
  const FamiliarTile({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.selected = false,
    this.selectedTileColor,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 16),
    this.isThreeLine = false,
    this.shape,
    super.key,
  });
  final Widget title;
  final Widget? subtitle, leading, trailing;
  final VoidCallback? onTap;
  final bool enabled, selected, isThreeLine;
  final Color? selectedTileColor;
  final EdgeInsetsGeometry contentPadding;
  final ShapeBorder? shape;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fore = enabled
        ? scheme.onSurface
        : scheme.onSurface.withValues(alpha: .45);
    final detail = enabled ? scheme.onSurfaceVariant : fore;
    final child = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (leading != null) ...[
          IconTheme.merge(
            data: IconThemeData(color: detail),
            child: leading!,
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DefaultTextStyle.merge(
                style: theme.textTheme.bodyLarge!.copyWith(color: fore),
                child: title,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                DefaultTextStyle.merge(
                  style: theme.textTheme.bodySmall!.copyWith(color: detail),
                  child: subtitle!,
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          IconTheme.merge(
            data: IconThemeData(color: detail),
            child: trailing!,
          ),
        ],
      ],
    );
    final padding = contentPadding.add(
      EdgeInsets.symmetric(vertical: subtitle == null ? 9 : 10),
    );
    final fill = selected
        ? (selectedTileColor ?? scheme.secondaryContainer)
        : Colors.transparent;
    if (onTap == null) {
      return Semantics(
        enabled: enabled,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(padding: padding, child: child),
        ),
      );
    }
    return FamiliarPressable(
      onPressed: enabled ? onTap : null,
      selected: selected,
      fill: fill,
      radius: 12,
      padding: padding,
      minimumSize: const Size(48, 48),
      child: child,
    );
  }
}

class FamiliarFilterChip extends StatelessWidget {
  const FamiliarFilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    super.key,
  });
  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return FamiliarPressable(
      onPressed: onSelected == null ? null : () => onSelected!(!selected),
      selected: selected,
      fill: selected ? s.secondaryContainer : Colors.transparent,
      edge: selected ? null : s.outlineVariant,
      foreground: selected ? s.onSecondaryContainer : s.onSurface,
      radius: 11,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: _FamiliarLabel(
          selected ? const FamiliarIcon(FamiliarGlyph.check, size: 18) : null,
          label,
        ),
      ),
    );
  }
}

class FamiliarChoiceChip extends FamiliarFilterChip {
  const FamiliarChoiceChip({
    required super.label,
    required super.selected,
    required super.onSelected,
    super.key,
  });
}

class FamiliarSwitchTile extends StatelessWidget {
  const FamiliarSwitchTile({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 16),
    super.key,
  });
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry contentPadding;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 150);
    return FamiliarPressable(
      onPressed: onChanged == null ? null : () => onChanged!(!value),
      button: false,
      toggled: value,
      padding: contentPadding.add(const EdgeInsets.symmetric(vertical: 8)),
      radius: 12,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DefaultTextStyle.merge(
                  style: theme.textTheme.bodyLarge!,
                  child: title,
                ),
                if (subtitle != null)
                  DefaultTextStyle.merge(
                    style: theme.textTheme.bodySmall!,
                    child: subtitle!,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          AnimatedContainer(
            duration: duration,
            width: 48,
            height: 28,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: value ? s.primary : s.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: value ? s.primary : s.outline),
            ),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value ? s.onPrimary : s.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class FamiliarCheckboxTile extends StatelessWidget {
  const FamiliarCheckboxTile({
    required this.title,
    required this.value,
    required this.onChanged,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 16),
    this.dense = false,
    this.controlAffinity = ListTileControlAffinity.leading,
    super.key,
  });
  final Widget title;
  final bool value, dense;
  final ValueChanged<bool?>? onChanged;
  final EdgeInsetsGeometry contentPadding;
  final ListTileControlAffinity controlAffinity;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return FamiliarPressable(
      onPressed: onChanged == null ? null : () => onChanged!(!value),
      button: false,
      checked: value,
      padding: contentPadding.add(const EdgeInsets.symmetric(vertical: 8)),
      radius: 12,
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: value ? s.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: value ? s.primary : s.outline,
                width: 1.5,
              ),
            ),
            child: value
                ? FamiliarIcon(
                    FamiliarGlyph.check,
                    size: 16,
                    color: s.onPrimary,
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DefaultTextStyle.merge(
              style: Theme.of(context).textTheme.bodyMedium!,
              child: title,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dialog route and focus trapping are Flutter's; its entire painted surface is
/// Familiar's instead of the default AlertDialog.
class FamiliarDialog extends StatelessWidget {
  const FamiliarDialog({
    required this.title,
    this.content,
    required this.actions,
    super.key,
  });
  final Widget title;
  final Widget? content;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: s.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: s.outlineVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .18),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: DefaultTextStyle.merge(
                    style: theme.textTheme.titleLarge!,
                    child: title,
                  ),
                ),
                if (content != null) ...[
                  const SizedBox(height: 12),
                  DefaultTextStyle.merge(
                    style: theme.textTheme.bodyMedium!,
                    child: content!,
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Generic custom hit target for content whose typography is already chosen.
class FamiliarTap extends StatelessWidget {
  const FamiliarTap({
    required this.child,
    required this.onTap,
    this.borderRadius,
    super.key,
  });
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;
  @override
  Widget build(BuildContext context) => FamiliarPressable(
    onPressed: onTap,
    radius: borderRadius?.topLeft.x ?? 12,
    padding: EdgeInsets.zero,
    inheritTextStyle: true,
    child: child,
  );
}

class FamiliarOption<T> {
  const FamiliarOption({required this.value, required this.child});
  final T value;
  final Widget child;
}

/// Single-choice control. The menu is an owned, scrollable dialog with standard
/// Navigator focus trapping and cancellation, not DropdownButton chrome.
class FamiliarSelectField<T> extends StatelessWidget {
  const FamiliarSelectField({
    required this.initialValue,
    required this.items,
    required this.onChanged,
    this.decoration = const InputDecoration(),
    this.isExpanded = true,
    super.key,
  });
  final T? initialValue;
  final List<FamiliarOption<T>> items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final bool isExpanded;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final label = decoration.labelText;
    final chosen = items.where((x) => x.value == initialValue).firstOrNull;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null) ...[
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: s.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
        ],
        FamiliarPressable(
          fill: s.surface,
          edge: s.outlineVariant,
          foreground: s.onSurface,
          radius: 12,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          onPressed: onChanged == null
              ? null
              : () async {
                  final selected = await showDialog<FamiliarOption<T>>(
                    context: context,
                    builder: (dialog) => FamiliarDialog(
                      title: Text(
                        label ??
                            (Localizations.localeOf(context).languageCode ==
                                    'ru'
                                ? 'Выберите вариант'
                                : 'Choose an option'),
                      ),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final item in items)
                            FamiliarPressable(
                              onPressed: () => Navigator.of(dialog).pop(item),
                              selected: item.value == initialValue,
                              fill: item.value == initialValue
                                  ? s.secondaryContainer
                                  : Colors.transparent,
                              radius: 10,
                              inheritTextStyle: true,
                              child: DefaultTextStyle.merge(
                                style: theme.textTheme.bodyLarge!,
                                child: item.child,
                              ),
                            ),
                        ],
                      ),
                      actions: [
                        FamiliarTextButton(
                          onPressed: () => Navigator.of(dialog).pop(),
                          child: Text(
                            MaterialLocalizations.of(context).cancelButtonLabel,
                          ),
                        ),
                      ],
                    ),
                  );
                  if (context.mounted && selected != null) {
                    onChanged?.call(selected.value);
                  }
                },
          child: Row(
            children: [
              Expanded(
                child: DefaultTextStyle.merge(
                  style: theme.textTheme.bodyLarge!,
                  child: chosen?.child ?? const SizedBox.shrink(),
                ),
              ),
              const FamiliarIcon(FamiliarGlyph.arrowDropDown),
            ],
          ),
        ),
      ],
    );
  }
}

/// Owns the visual notice surface. ScaffoldMessenger retains queueing, lifetime,
/// route transitions and live-region accessibility. Default SnackBar paint is off.
class FamiliarSnackBar extends SnackBar {
  FamiliarSnackBar({required Widget content, super.key})
    : super(
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        content: _FamiliarNotice(content: content),
        behavior: SnackBarBehavior.floating,
      );
}

class _FamiliarNotice extends StatelessWidget {
  const _FamiliarNotice({required this.content});
  final Widget content;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: s.inverseSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: DefaultTextStyle.merge(
          style: theme.textTheme.bodyMedium!.copyWith(
            color: s.onInverseSurface,
          ),
          child: content,
        ),
      ),
    );
  }
}
