import 'dart:convert';
import 'dart:typed_data';

import 'plugin_catalog.dart';

/// Local inert comparison of two exact validated immutable fixture revisions.
/// Does not authorize the backend comparison operation, or make a network call.
int comparePluginVersions(PluginVersion left, PluginVersion right) {
  final a = left.version.split('.').map(int.parse).toList();
  final b = right.version.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    final n = a[i].compareTo(b[i]);
    if (n != 0) return n;
  }
  return left.revision.compareTo(right.revision);
}

enum PluginDiffKind { context, removed, added }

class PluginDiffLine {
  const PluginDiffLine(this.kind, this.text, this.oldNumber, this.newNumber);
  final PluginDiffKind kind;
  final String text;
  final int? oldNumber, newNumber;
}

class PluginDiffPair {
  const PluginDiffPair(this.before, this.after);
  final PluginDiffLine? before, after;
}

/// LCS for modest spans, with common boundaries stripped. Oversized work uses
/// an exact delete/insert block rather than misleading approximate matching.
List<PluginDiffLine> pluginDiffLines(String? before, String? after) {
  List<String> split(String? text) =>
      text == null || text.isEmpty ? const [] : text.split('\n');
  final a = split(before), b = split(after);
  if (a.length + b.length > 65536) {
    throw const PluginCatalogFailure(PluginCatalogFailureKind.malformed);
  }
  final output = <PluginDiffLine>[];
  void same(int i, int j) =>
      output.add(PluginDiffLine(PluginDiffKind.context, a[i], i + 1, j + 1));
  void remove(int i) =>
      output.add(PluginDiffLine(PluginDiffKind.removed, a[i], i + 1, null));
  void add(int j) =>
      output.add(PluginDiffLine(PluginDiffKind.added, b[j], null, j + 1));
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    same(start, start);
    start++;
  }
  var endA = a.length, endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    endA--;
    endB--;
  }
  final n = endA - start, m = endB - start;
  if (n == 0 || m == 0 || (n + 1) * (m + 1) > 250000) {
    for (var i = start; i < endA; i++) {
      remove(i);
    }
    for (var j = start; j < endB; j++) {
      add(j);
    }
  } else {
    final width = m + 1;
    final lcs = Uint32List((n + 1) * width);
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        final k = i * width + j;
        if (a[start + i] == b[start + j]) {
          lcs[k] = lcs[k + width + 1] + 1;
        } else {
          final down = lcs[k + width], right = lcs[k + 1];
          lcs[k] = down > right ? down : right;
        }
      }
    }
    var i = 0, j = 0;
    while (i < n || j < m) {
      if (i < n && j < m && a[start + i] == b[start + j]) {
        same(start + i++, start + j++);
      } else if (i < n &&
          (j == m || lcs[(i + 1) * width + j] >= lcs[i * width + j + 1])) {
        remove(start + i++);
      } else {
        add(start + j++);
      }
    }
  }
  for (var k = 0; k < a.length - endA; k++) {
    same(endA + k, endB + k);
  }
  return List.unmodifiable(output);
}

/// Align contiguous change runs, preserving side-specific order and padding
/// only the shorter side. Context has one original line on each side.
List<PluginDiffPair> pluginDiffPairs(List<PluginDiffLine> lines) {
  final pairs = <PluginDiffPair>[];
  var i = 0;
  while (i < lines.length) {
    if (lines[i].kind == PluginDiffKind.context) {
      pairs.add(PluginDiffPair(lines[i], lines[i]));
      i++;
      continue;
    }
    final removed = <PluginDiffLine>[], added = <PluginDiffLine>[];
    while (i < lines.length && lines[i].kind != PluginDiffKind.context) {
      final line = lines[i++];
      (line.kind == PluginDiffKind.removed ? removed : added).add(line);
    }
    final count = removed.length > added.length ? removed.length : added.length;
    for (var j = 0; j < count; j++) {
      pairs.add(
        PluginDiffPair(
          j < removed.length ? removed[j] : null,
          j < added.length ? added[j] : null,
        ),
      );
    }
  }
  return List.unmodifiable(pairs);
}

enum PluginDiffSectionKind { metadata, capabilities, schema, document }

class PluginDiffSection {
  PluginDiffSection(this.kind, this.name, this.before, this.after)
    : lines = pluginDiffLines(before, after);
  final PluginDiffSectionKind kind;
  final String name;
  final String? before, after;
  final List<PluginDiffLine> lines;
  bool get changed => before != after;
  int get additions =>
      lines.where((v) => v.kind == PluginDiffKind.added).length;
  int get deletions =>
      lines.where((v) => v.kind == PluginDiffKind.removed).length;
}

String _pretty(Object? value) =>
    const JsonEncoder.withIndent('  ').convert(value);
Map<String, Object> _metadata(PluginDetail d) => {
  'name': d.summary.name,
  'author': d.summary.authorClaim,
  'provenance': d.provenanceClaim,
  'changelog': d.changelog,
  'version': d.summary.ref.version,
  'revision': d.summary.ref.revision,
};

Map<String, Object> _argument(PluginArgument arg) => switch (arg.type) {
  PluginValueType.string => {
    'maxLength': arg.maxLength!,
    'type': arg.type.name,
  },
  PluginValueType.integer => {
    'maximum': arg.maximum!,
    'minimum': arg.minimum!,
    'type': arg.type.name,
  },
  PluginValueType.boolean => {'type': arg.type.name},
};

Map<String, String> _schemas(PluginDetail detail) => {
  for (final action in detail.actions)
    action.name: _pretty({
      'arguments': {
        for (final k in action.arguments.keys.toList()..sort())
          k: _argument(action.arguments[k]!),
      },
      'capability': action.capability,
      'result': {
        for (final k in action.results.keys.toList()..sort())
          k: action.results[k]!.name,
      },
    }),
};

class PluginRevisionDiff {
  PluginRevisionDiff._(this.before, this.after, this.sections);
  factory PluginRevisionDiff.fromDetails(
    PluginDetail before,
    PluginDetail after, {
    required PluginSummary expectedBefore,
    required PluginSummary expectedAfter,
  }) {
    if (!before.summary.matches(expectedBefore) ||
        !after.summary.matches(expectedAfter) ||
        before.summary.executable ||
        after.summary.executable ||
        before.summary.ref.pluginId != after.summary.ref.pluginId ||
        comparePluginVersions(before.summary.ref, after.summary.ref) >= 0) {
      throw const PluginCatalogFailure(PluginCatalogFailureKind.mismatch);
    }
    final sections = <PluginDiffSection>[
      PluginDiffSection(
        PluginDiffSectionKind.metadata,
        'manifest',
        _pretty(_metadata(before)),
        _pretty(_metadata(after)),
      ),
      PluginDiffSection(
        PluginDiffSectionKind.capabilities,
        'capabilities',
        _pretty(before.summary.capabilities),
        _pretty(after.summary.capabilities),
      ),
    ];
    void union(
      PluginDiffSectionKind kind,
      Map<String, String> a,
      Map<String, String> b,
    ) {
      for (final k in {...a.keys, ...b.keys}.toList()..sort()) {
        sections.add(PluginDiffSection(kind, k, a[k], b[k]));
      }
    }

    union(PluginDiffSectionKind.schema, _schemas(before), _schemas(after));
    union(PluginDiffSectionKind.document, before.files, after.files);
    return PluginRevisionDiff._(
      before.summary,
      after.summary,
      List.unmodifiable(sections),
    );
  }

  final PluginSummary before, after;
  final List<PluginDiffSection> sections;
  int get changedCount => sections.where((v) => v.changed).length;
  int get additions => sections.fold(0, (n, v) => n + v.additions);
  int get deletions => sections.fold(0, (n, v) => n + v.deletions);
}
