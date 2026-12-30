import 'package:flutter/material.dart';

/// Real editable controller: syntax styling only, no parser, shell or code
/// execution. Text, selection, cursor and IME composing text are unchanged.
class SyntaxEditingController extends TextEditingController {
  SyntaxEditingController({super.text, this.code = false});
  final bool code;
  static final _codeTokens = RegExp(
    r'\b(?:if|else|for|return|class|def|const|final|import|true|false|null|none)\b|\x22[^\x22\n]*\x22|\x27[^\x27\n]*\x27|\b\d+(?:\.\d+)?\b',
  );
  static final _yamlKey = RegExp(r'^\s*[A-Za-z0-9_-]+\s*:');
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final high = MediaQuery.highContrastOf(context);
    final primary = high
        ? theme.colorScheme.onSurface
        : dark
        ? const Color(0xFFF9B9D2)
        : const Color(0xFF8F2B61);
    final secondary = high
        ? theme.colorScheme.onSurface
        : dark
        ? const Color(0xFFB7C7FF)
        : const Color(0xFF435A9D);
    final literal = high
        ? theme.colorScheme.onSurface
        : dark
        ? const Color(0xFF9DE0BE)
        : const Color(0xFF22694B);
    final spans = <TextSpan>[];
    var fenced = false;
    for (final match in RegExp(r'[^\n]*\n|[^\n]+$').allMatches(text)) {
      final line = match.group(0)!;
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('```')) {
        fenced = !fenced;
        spans.add(
          TextSpan(
            text: line,
            style: TextStyle(color: secondary, fontWeight: FontWeight.w600),
          ),
        );
      } else if (!code && !fenced && trimmed.startsWith('#')) {
        spans.add(
          TextSpan(
            text: line,
            style: TextStyle(color: primary, fontWeight: FontWeight.w600),
          ),
        );
      } else if (!code && !fenced && _yamlKey.hasMatch(line)) {
        final key = _yamlKey.firstMatch(line)!;
        spans.add(
          TextSpan(
            text: line.substring(0, key.end),
            style: TextStyle(color: secondary, fontWeight: FontWeight.w600),
          ),
        );
        spans.add(TextSpan(text: line.substring(key.end)));
      } else if (fenced || code) {
        var index = 0;
        for (final token in _codeTokens.allMatches(line)) {
          if (token.start > index) {
            spans.add(TextSpan(text: line.substring(index, token.start)));
          }
          spans.add(
            TextSpan(
              text: token.group(0),
              style: TextStyle(color: literal),
            ),
          );
          index = token.end;
        }
        if (index < line.length) {
          spans.add(TextSpan(text: line.substring(index)));
        }
      } else {
        spans.add(TextSpan(text: line));
      }
    }
    return TextSpan(style: style, children: spans);
  }
}
