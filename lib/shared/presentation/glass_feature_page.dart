import 'package:familiar/shared/presentation/familiar_icon.dart';

import 'familiar_controls.dart';
import 'familiar_editorial.dart';

import 'package:flutter/material.dart';

/// Shared full-screen presentation for feature pages on the porcelain/sakura
/// surface. No data or navigation ownership; the feature supplies its content.
class GlassFeaturePage extends StatelessWidget {
  const GlassFeaturePage({
    required this.title,
    required this.children,
    this.trailing,
    this.controller,
    this.maxContentWidth = 1000,
    this.editorialHeader = false,
    super.key,
  });
  final String title;
  final Widget? trailing;
  final ScrollController? controller;
  final List<Widget> children;
  final double maxContentWidth;
  final bool editorialHeader;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [
                    Color(0xFF22202A),
                    Color(0xFF312635),
                    Color(0xFF232832),
                  ]
                : const [
                    Color(0xFFFFF8EE),
                    Color(0xFFFFEEF2),
                    Color(0xFFE9E9F7),
                  ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: editorialHeader
                        ? maxContentWidth + 32
                        : double.infinity,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                    child: Row(
                      children: [
                        FamiliarIconButton(
                          tooltip: MaterialLocalizations.of(context)
                              .backButtonTooltip,
                          icon: const FamiliarIcon(
                            FamiliarGlyph.arrowBackIosNew,
                          ),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: editorialHeader
                                  ? FamiliarEditorialType.detail(context)
                                  : theme.textTheme.titleLarge,
                            ),
                          ),
                        ),
                        ?trailing,
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxContentWidth),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
