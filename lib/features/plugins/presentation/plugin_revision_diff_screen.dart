import 'package:flutter/material.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_editorial.dart';
import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../domain/plugin_catalog.dart';
import '../domain/plugin_revision_diff.dart';

String _t(BuildContext c, String en, String ru) =>
    Localizations.localeOf(c).languageCode == 'ru' ? ru : en;

enum _DiffMode { unified, split }

class PluginRevisionDiffScreen extends StatefulWidget {
  const PluginRevisionDiffScreen({
    required this.repository,
    required this.before,
    required this.after,
    super.key,
  });
  final PluginCatalogRepository repository;
  final PluginSummary before, after;
  @override
  State<PluginRevisionDiffScreen> createState() =>
      _PluginRevisionDiffScreenState();
}

class _PluginRevisionDiffScreenState extends State<PluginRevisionDiffScreen> {
  late Future<PluginRevisionDiff> _comparison;
  _DiffMode? _chosen;
  final _scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    _comparison = _load();
  }

  Future<PluginRevisionDiff> _load() async {
    // This repository is only the existing demo fixture. No HTTP, owner proof,
    // permission grant or comparison fetch is introduced by this route.
    final values = await Future.wait([
      widget.repository.detail(widget.before),
      widget.repository.detail(widget.after),
    ]);
    if (values[0] == null || values[1] == null) {
      throw const PluginCatalogFailure(PluginCatalogFailureKind.missing);
    }
    return PluginRevisionDiff.fromDetails(
      values[0]!,
      values[1]!,
      expectedBefore: widget.before,
      expectedAfter: widget.after,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide =
          constraints.maxWidth >= 740 &&
          MediaQuery.textScalerOf(context).scale(14) <= 21;
      final mode = _chosen ?? (wide ? _DiffMode.split : _DiffMode.unified);
      return GlassFeaturePage(
        title: _t(context, 'Revision diff', 'Сравнение версий'),
        editorialHeader: true,
        maxContentWidth: 1120,
        controller: _scroll,
        children: [
          Text(
            _t(
              context,
              'Offline demo · read-only · not approved or executable',
              'Демо без подключения · только чтение · не одобрено и не исполняется',
            ),
            style: FamiliarEditorialType.secondary(context),
          ),
          const SizedBox(height: 12),
          Text(widget.after.name, style: FamiliarEditorialType.page(context)),
          const SizedBox(height: 8),
          FutureBuilder<PluginRevisionDiff>(
            future: _comparison,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const FamiliarLinearProgress();
              }
              if (snapshot.hasError || !snapshot.hasData) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _t(
                        context,
                        'Both exact revisions could not be verified. No comparison is shown.',
                        'Не удалось проверить обе точные версии. Сравнение не отображается.',
                      ),
                      style: FamiliarEditorialType.body(context),
                    ),
                    FamiliarTextButton(
                      onPressed: () => setState(() => _comparison = _load()),
                      child: Text(_t(context, 'Retry', 'Повторить')),
                    ),
                  ],
                );
              }
              final diff = snapshot.data!;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _RefBlockPair(
                    before: diff.before,
                    after: diff.after,
                    wider: wide,
                  ),
                  const SizedBox(height: 16),
                  FamiliarSectionHeading(_t(context, 'Changes', 'Изменения')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        _t(
                          context,
                          '${diff.changedCount} changed sections',
                          'Изменено разделов: ${diff.changedCount}',
                        ),
                        style: FamiliarEditorialType.secondary(context),
                      ),
                      Text(
                        '+${diff.additions} / −${diff.deletions}',
                        style: FamiliarEditorialType.item(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FamiliarChoiceChip(
                        key: const Key('pluginDiffUnified'),
                        selected: mode == _DiffMode.unified,
                        onSelected: (_) =>
                            setState(() => _chosen = _DiffMode.unified),
                        label: Text(_t(context, 'Unified', 'Единый')),
                      ),
                      FamiliarChoiceChip(
                        key: const Key('pluginDiffSplit'),
                        selected: mode == _DiffMode.split,
                        onSelected: (_) =>
                            setState(() => _chosen = _DiffMode.split),
                        label: Text(_t(context, 'Side by side', 'Две колонки')),
                      ),
                    ],
                  ),
                  if (!wide && mode == _DiffMode.split)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _t(
                          context,
                          'Scroll horizontally inside each comparison.',
                          'Внутри сравнения можно прокручивать по горизонтали.',
                        ),
                        style: FamiliarEditorialType.meta(context),
                      ),
                    ),
                  const SizedBox(height: 16),
                  for (final section in diff.sections)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _DiffSectionView(
                        key: ValueKey('${section.kind.name}:${section.name}'),
                        section: section,
                        mode: mode,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      );
    },
  );
}

class _RefBlockPair extends StatelessWidget {
  const _RefBlockPair({
    required this.before,
    required this.after,
    required this.wider,
  });
  final PluginSummary before, after;
  final bool wider;
  @override
  Widget build(BuildContext context) {
    final old = _RefBlock(summary: before, label: _t(context, 'Before', 'До'));
    final next = _RefBlock(
      summary: after,
      label: _t(context, 'After', 'После'),
    );
    return FamiliarEditorialSurface(
      padding: const EdgeInsets.all(14),
      child: wider
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: old),
                const SizedBox(width: 20),
                Expanded(child: next),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                old,
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: FamiliarEditorialDivider(),
                ),
                next,
              ],
            ),
    );
  }
}

class _RefBlock extends StatelessWidget {
  const _RefBlock({required this.summary, required this.label});
  final PluginSummary summary;
  final String label;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '$label · ${summary.ref.label}',
        style: FamiliarEditorialType.section(context),
      ),
      SelectableText(
        summary.ref.key,
        style: FamiliarEditorialType.meta(context),
      ),
      const SizedBox(height: 4),
      Text(
        _t(
          context,
          'Declared author (unverified)',
          'Заявленный автор (не проверен)',
        ),
        style: FamiliarEditorialType.meta(context),
      ),
      SelectableText(
        summary.authorClaim,
        style: FamiliarEditorialType.item(context),
      ),
      Text(
        summary.submitter == PluginSubmitter.assistessaDraft
            ? _t(
                context,
                'Assistessa draft fixture',
                'Пример черновика Ассистессы',
              )
            : _t(context, 'Owner local fixture', 'Локальный пример владельца'),
        style: FamiliarEditorialType.meta(context),
      ),
      Text(
        summary.status == PluginDraftStatus.reviewRequested
            ? _t(
                context,
                'Review requested (not approval)',
                'Запрошена проверка (не одобрение)',
              )
            : _t(context, 'Draft', 'Черновик'),
        style: FamiliarEditorialType.secondary(context),
      ),
      const SizedBox(height: 4),
      Text(
        _t(
          context,
          'Content SHA-256 (not a signature)',
          'SHA-256 содержимого (не подпись)',
        ),
        style: FamiliarEditorialType.meta(context),
      ),
      SelectableText(
        summary.contentDigest,
        style: FamiliarEditorialType.meta(context)
            .copyWith(fontFamily: 'monospace'),
      ),
    ],
  );
}

class _DiffSectionView extends StatefulWidget {
  const _DiffSectionView({
    required this.section,
    required this.mode,
    super.key,
  });
  final PluginDiffSection section;
  final _DiffMode mode;
  @override
  State<_DiffSectionView> createState() => _DiffSectionViewState();
}

class _DiffSectionViewState extends State<_DiffSectionView> {
  bool? _expanded;
  bool _allContext = false;
  int _page = 0;
  static const _pageSize = 64;
  late final ScrollController _horizontal = ScrollController();
  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _DiffSectionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) _page = 0;
  }

  String _name(BuildContext context) => switch (widget.section.kind) {
    PluginDiffSectionKind.metadata => _t(
      context,
      'Manifest metadata',
      'Метаданные манифеста',
    ),
    PluginDiffSectionKind.capabilities => _t(
      context,
      'Declared capabilities',
      'Заявленные возможности',
    ),
    PluginDiffSectionKind.schema =>
      '${_t(context, 'Action schema', 'Схема действия')}: ${widget.section.name}',
    PluginDiffSectionKind.document => widget.section.name,
  };
  @override
  Widget build(BuildContext context) {
    final s = widget.section;
    final expanded = _expanded ?? s.changed;
    // Keep full exact data in model; collapse only unchanged context in view.
    // A compact, bounded window prevents thousands of render objects.
    final lines = s.lines;
    final pairs = pluginDiffPairs(lines);
    final maxNumber = lines.fold<int>(1, (m, line) {
      final old = line.oldNumber ?? 0;
      final next = line.newNumber ?? 0;
      return [m, old, next].reduce((a, b) => a > b ? a : b);
    });
    final digits = maxNumber.toString().length;
    final items = <Object>[];
    final source = widget.mode == _DiffMode.unified
        ? lines.cast<Object>()
        : pairs.cast<Object>();
    bool unchanged(Object row) => row is PluginDiffLine
        ? row.kind == PluginDiffKind.context
        : (row as PluginDiffPair).before?.kind == PluginDiffKind.context;
    var i = 0;
    while (i < source.length) {
      if (_allContext || !s.changed || !unchanged(source[i])) {
        items.add(source[i++]);
        continue;
      }
      final start = i;
      while (i < source.length && unchanged(source[i])) {
        i++;
      }
      final count = i - start;
      if (count <= 8) {
        items.addAll(source.getRange(start, i));
      } else {
        items.addAll(source.getRange(start, start + 3));
        items.add(count - 6);
        items.addAll(source.getRange(i - 3, i));
      }
    }
    final maxPage = items.isEmpty ? 0 : (items.length - 1) ~/ _pageSize;
    final current = _page.clamp(0, maxPage);
    final visible = items.skip(current * _pageSize).take(_pageSize);
    return FamiliarEditorialSurface(
      padding: const EdgeInsets.all(0),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: expanded,
            child: FamiliarTap(
              key: Key('pluginDiffSection:${s.kind.name}:${s.name}'),
              onTap: () => setState(() => _expanded = !expanded),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _name(context),
                            style: FamiliarEditorialType.item(context),
                          ),
                        ),
                        Text(
                          expanded ? '−' : '+',
                          style: FamiliarEditorialType.section(context),
                        ),
                      ],
                    ),
                    Text(
                      s.changed
                          ? '+${s.additions} / −${s.deletions}'
                          : _t(context, 'Unchanged', 'Без изменений'),
                      style: FamiliarEditorialType.secondary(context),
                    ),
                    if (s.before == null || s.after == null)
                      Text(
                        s.before == null
                            ? _t(context, 'Added section', 'Добавленный раздел')
                            : _t(
                                context,
                                'Removed section',
                                'Удалённый раздел',
                              ),
                        style: FamiliarEditorialType.meta(context),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (expanded) ...[
            const FamiliarEditorialDivider(),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_t(context, 'Empty content', 'Пустое содержимое')),
              ),
            if (items.isNotEmpty)
              LayoutBuilder(
                builder: (context, constraints) {
                  final split = widget.mode == _DiffMode.split;
                  final width = split && constraints.maxWidth < 680
                      ? 680.0
                      : constraints.maxWidth;
                  final content = SizedBox(
                    width: width,
                    child: Column(
                      children: [
                        if (split)
                          Row(
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Text(
                                    _t(context, 'Before', 'До'),
                                    style: FamiliarEditorialType.meta(context),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Text(
                                    _t(context, 'After', 'После'),
                                    style: FamiliarEditorialType.meta(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        for (final row in visible)
                          if (row is int)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: FamiliarTextButton(
                                onPressed: () => setState(() {
                                  _allContext = true;
                                  _page = 0;
                                }),
                                child: Text(
                                  _t(
                                    context,
                                    'Show $row unchanged lines',
                                    'Показать строк без изменений: $row',
                                  ),
                                ),
                              ),
                            )
                          else if (row is PluginDiffLine)
                            _LineView(line: row, unified: true, digits: digits)
                          else
                            _PairView(
                              pair: row as PluginDiffPair,
                              digits: digits,
                            ),
                      ],
                    ),
                  );
                  if (width > constraints.maxWidth) {
                    return Scrollbar(
                      controller: _horizontal,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _horizontal,
                        scrollDirection: Axis.horizontal,
                        child: content,
                      ),
                    );
                  }
                  return content;
                },
              ),
            if (_allContext && s.changed)
              FamiliarTextButton(
                onPressed: () => setState(() {
                  _allContext = false;
                  _page = 0;
                }),
                child: Text(
                  _t(
                    context,
                    'Collapse unchanged context',
                    'Свернуть неизменённые строки',
                  ),
                ),
              ),
            if (maxPage > 0)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FamiliarTextButton(
                      onPressed: current > 0
                          ? () => setState(() => _page = current - 1)
                          : null,
                      child: Text(
                        _t(context, 'Previous lines', 'Предыдущие строки'),
                      ),
                    ),
                    Text('${current + 1} / ${maxPage + 1}'),
                    FamiliarTextButton(
                      onPressed: current < maxPage
                          ? () => setState(() => _page = current + 1)
                          : null,
                      child: Text(
                        _t(context, 'Next lines', 'Следующие строки'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _PairView extends StatelessWidget {
  const _PairView({required this.pair, required this.digits});
  final PluginDiffPair pair;
  final int digits;
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _LineView(
            line: pair.before,
            unified: false,
            isBefore: true,
            digits: digits,
          ),
        ),
        Container(width: 1, color: FamiliarEditorialTheme.of(context).divider),
        Expanded(
          child: _LineView(line: pair.after, unified: false, digits: digits),
        ),
      ],
    ),
  );
}

class _LineView extends StatelessWidget {
  const _LineView({
    required this.line,
    required this.unified,
    this.isBefore = false,
    required this.digits,
  });
  final PluginDiffLine? line;
  final bool unified, isBefore;
  final int digits;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = FamiliarEditorialTheme.of(context);
    final v = line;
    final kind = v?.kind;
    final fill = switch (kind) {
      PluginDiffKind.added =>
        dark ? const Color(0xFF203C30) : const Color(0xFFE0F3E6),
      PluginDiffKind.removed =>
        dark ? const Color(0xFF482C35) : const Color(0xFFF9E0E2),
      _ => Colors.transparent,
    };
    final sign = switch (kind) {
      PluginDiffKind.added => '+',
      PluginDiffKind.removed => '−',
      _ => ' ',
    };
    final old = v?.oldNumber?.toString() ?? '';
    final next = v?.newNumber?.toString() ?? '';
    final numbers = unified ? '$old / $next' : (isBefore ? old : next);
    final numberWidth =
        MediaQuery.textScalerOf(context).scale(13) * (digits * .65 + .3);
    final signWidth = MediaQuery.textScalerOf(context).scale(13) * .86;
    final type = FamiliarEditorialType.meta(context)
        .copyWith(fontFamily: 'monospace', color: palette.primary);
    final kindLabel = switch (kind) {
      PluginDiffKind.added => _t(context, 'Added line', 'Добавленная строка'),
      PluginDiffKind.removed => _t(context, 'Removed line', 'Удалённая строка'),
      PluginDiffKind.context => _t(
        context,
        'Unchanged line',
        'Неизменённая строка',
      ),
      null => _t(context, 'No matching line', 'Нет соответствующей строки'),
    };
    return ColoredBox(
      color: fill,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label:
                  '$kindLabel ${_t(context, 'Before', 'До')} $old, ${_t(context, 'After', 'После')} $next',
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    if (unified)
                      SizedBox(
                        width: numberWidth,
                        child: Text(
                          old,
                          style: type,
                          textAlign: TextAlign.right,
                        ),
                      ),
                    SizedBox(
                      width: numberWidth,
                      child: Text(
                        unified ? next : numbers,
                        style: type,
                        textAlign: TextAlign.right,
                      ),
                    ),
                    SizedBox(
                      width: signWidth + 4,
                      child: Text(
                        sign,
                        style: type,
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (v != null)
              Expanded(
                child: SelectableText(
                  v.text,
                  key: ValueKey(
                    'diffLine:${v.kind.name}:${v.oldNumber}:${v.newNumber}:$isBefore',
                  ),
                  style: type,
                ),
              ),
            if (v == null) const Expanded(child: SizedBox.shrink()),
          ],
        ),
      ),
    );
  }
}
