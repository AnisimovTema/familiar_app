import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The field's painted chrome, labels, hint, support text and counter are
/// Familiar-owned. The undecorated TextField retains Flutter's tested native
/// text input/selection/IME/autofill infrastructure, not Material decoration.
class FamiliarTextField extends StatefulWidget {
  const FamiliarTextField({
    required this.controller,
    this.decoration = const InputDecoration(),
    this.enabled = true,
    this.readOnly = false,
    this.obscureText = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.autofillHints = const <String>[],
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.maxLength,
    this.minLines,
    this.maxLines = 1,
    this.style,
    this.onChanged,
    this.onSubmitted,
    this.errorText,
    this.externalFocusChrome = false,
    this.focusNode,
    super.key,
  });
  final TextEditingController? controller;
  final InputDecoration decoration;
  final bool enabled, readOnly, obscureText, autocorrect, enableSuggestions;
  final Iterable<String>? autofillHints;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength, minLines, maxLines;
  final TextStyle? style;
  final ValueChanged<String>? onChanged, onSubmitted;
  final String? errorText;

  /// Bare fields in a composite may delegate their focus ring to that surface.
  /// Error chrome and native input focus remain local.
  final bool externalFocusChrome;
  final FocusNode? focusNode;
  @override
  State<FamiliarTextField> createState() => _FamiliarTextFieldState();
}

class _FamiliarTextFieldState extends State<FamiliarTextField> {
  late TextEditingController _controller;
  late bool _owned;
  late FocusNode _focus;
  late bool _ownedFocus;
  @override
  void initState() {
    super.initState();
    _attach();
    _attachFocus();
  }

  void _attachFocus() {
    _ownedFocus = widget.focusNode == null;
    _focus = widget.focusNode ?? FocusNode();
    _focus.addListener(_redraw);
  }

  void _detachFocus() {
    _focus.removeListener(_redraw);
    if (_ownedFocus) _focus.dispose();
  }

  void _attach() {
    _owned = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    _controller.addListener(_redraw);
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  void _detach() {
    _controller.removeListener(_redraw);
    if (_owned) _controller.dispose();
  }

  @override
  void didUpdateWidget(covariant FamiliarTextField old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      _detachFocus();
      _attachFocus();
    }
    if (old.controller != widget.controller) {
      _detach();
      _attach();
    }
  }

  @override
  void dispose() {
    _detachFocus();
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final label = widget.decoration.labelText;
    final hint = widget.decoration.hintText;
    final error = widget.errorText ?? widget.decoration.errorText;
    final helper = widget.decoration.helperText;
    final counter = widget.decoration.counterText;
    final bare = widget.decoration.border == InputBorder.none;
    final textStyle =
        (theme.textTheme.bodyLarge ?? const TextStyle(fontSize: 16))
            .merge(widget.style)
            .copyWith(color: widget.enabled ? s.onSurface : s.onSurfaceVariant);
    final captionStyle = theme.textTheme.bodySmall?.copyWith(
      color: s.onSurfaceVariant,
    );
    final focus = _focus.hasFocus && widget.enabled;
    final radius = BorderRadius.circular(12);
    final field = Semantics(
      label: label ?? hint,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_controller.text.isEmpty && hint != null)
            IgnorePointer(
              child: ExcludeSemantics(
                child: Text(
                  hint,
                  style: textStyle.copyWith(color: s.onSurfaceVariant),
                ),
              ),
            ),
          TextField(
            key: const ValueKey('familiar-native-editable'),
            controller: _controller,
            focusNode: _focus,
            decoration: null,
            enabled: widget.enabled,
            readOnly: widget.readOnly,
            obscureText: widget.obscureText,
            autocorrect: widget.autocorrect,
            enableSuggestions: widget.enableSuggestions,
            autofillHints: widget.autofillHints,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            inputFormatters: widget.inputFormatters,
            maxLength: widget.maxLength,
            minLines: widget.minLines,
            maxLines: widget.maxLines,
            style: textStyle,
            cursorColor: s.primary,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
          ),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null) ...[
          ExcludeSemantics(
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: focus ? s.primary : s.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
        GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.translucent,
          onTap: widget.enabled ? () => _focus.requestFocus() : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: bare ? Colors.transparent : s.surface,
              borderRadius: radius,
              border: Border.all(
                color:
                    bare &&
                        (!focus || widget.externalFocusChrome) &&
                        error == null
                    ? Colors.transparent
                    : s.outlineVariant,
              ),
            ),
            // Keep the foreground wrapper mounted while focus/error changes;
            // conditionally removing it would dispose the live EditableText/IME.
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: error != null
                    ? s.error
                    : focus && !widget.externalFocusChrome
                    ? (widget.decoration.focusedBorder?.borderSide.color ??
                          s.primary)
                    : Colors.transparent,
                width: error != null || MediaQuery.highContrastOf(context)
                    ? 2
                    : (widget.decoration.focusedBorder?.borderSide.width ?? 2),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.decoration.prefixIcon != null) ...[
                  IconTheme.merge(
                    data: IconThemeData(color: s.onSurfaceVariant, size: 22),
                    child: widget.decoration.prefixIcon!,
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(child: field),
                if (widget.decoration.suffixIcon != null) ...[
                  const SizedBox(width: 4),
                  widget.decoration.suffixIcon!,
                ],
              ],
            ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 4),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: theme.textTheme.bodySmall?.copyWith(color: s.error),
            ),
          ),
        ],
        if (error == null && helper != null) ...[
          const SizedBox(height: 4),
          Text(helper, style: captionStyle),
        ],
        if (widget.maxLength != null && counter != '') ...[
          const SizedBox(height: 4),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Text(
              counter ??
                  '${_controller.text.characters.length}/${widget.maxLength}',
              style: captionStyle,
            ),
          ),
        ],
      ],
    );
  }
}

/// Flutter FormField provides validation lifecycle; every painted part is the
/// same FamiliarTextField. The caller retains its actual controller/autofill.
class FamiliarFormField extends StatefulWidget {
  const FamiliarFormField({
    required this.controller,
    this.decoration = const InputDecoration(),
    this.validator,
    this.onChanged,
    this.onFieldSubmitted,
    this.readOnly = false,
    this.obscureText = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.autofillHints = const <String>[],
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.maxLength,
    this.minLines,
    this.maxLines = 1,
    this.style,
    super.key,
  });
  final TextEditingController? controller;
  final InputDecoration decoration;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged, onFieldSubmitted;
  final bool readOnly, obscureText, autocorrect, enableSuggestions;
  final Iterable<String>? autofillHints;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength, minLines, maxLines;
  final TextStyle? style;
  @override
  State<FamiliarFormField> createState() => _FamiliarFormFieldState();
}

class _FamiliarFormFieldState extends State<FamiliarFormField> {
  late TextEditingController _controller;
  late bool _owned;
  late String _initial;
  @override
  void initState() {
    super.initState();
    _attach();
  }

  void _attach() {
    _owned = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    _initial = _controller.text;
  }

  @override
  void didUpdateWidget(covariant FamiliarFormField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (_owned) _controller.dispose();
      _attach();
    }
  }

  @override
  void dispose() {
    if (_owned) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormField<String>(
    initialValue: _initial,
    validator: widget.validator == null
        ? null
        : (_) => widget.validator!(_controller.text),
    onReset: () => _controller.text = _initial,
    builder: (field) => FamiliarTextField(
      controller: _controller,
      decoration: widget.decoration,
      errorText: field.errorText,
      readOnly: widget.readOnly,
      obscureText: widget.obscureText,
      autocorrect: widget.autocorrect,
      enableSuggestions: widget.enableSuggestions,
      autofillHints: widget.autofillHints,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      inputFormatters: widget.inputFormatters,
      maxLength: widget.maxLength,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      style: widget.style,
      onSubmitted: widget.onFieldSubmitted,
      onChanged: (v) {
        field.didChange(v);
        widget.onChanged?.call(v);
      },
    ),
  );
}
