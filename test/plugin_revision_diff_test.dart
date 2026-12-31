import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/plugins/data/plugin_catalog_v08_fixture.dart';
import 'package:familiar/features/plugins/data/demo_plugin_catalog_repository.dart';
import 'package:familiar/features/plugins/domain/plugin_catalog.dart';
import 'package:familiar/features/plugins/domain/plugin_revision_diff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'insert delete unequal spans and context keep both exact texts and numbers',
    () {
      final lines = pluginDiffLines(
        'alpha\nbeta\ngamma\nend',
        'alpha\nnew\nmore\nextra\nend',
      );
      expect(
        lines.where((v) => v.kind == PluginDiffKind.removed).map((v) => v.text),
        ['beta', 'gamma'],
      );
      expect(
        lines.where((v) => v.kind == PluginDiffKind.added).map((v) => v.text),
        ['new', 'more', 'extra'],
      );
      expect(
        lines.where((v) => v.oldNumber != null).map((v) => v.text).join('\n'),
        'alpha\nbeta\ngamma\nend',
      );
      expect(
        lines.where((v) => v.newNumber != null).map((v) => v.text).join('\n'),
        'alpha\nnew\nmore\nextra\nend',
      );
      final pairs = pluginDiffPairs(lines);
      expect(pairs[3].before, isNull);
      expect(pairs[3].after!.text, 'extra');
      expect(pairs.last.before!.oldNumber, 4);
      expect(pairs.last.after!.newNumber, 5);
    },
  );
  test('identical, absent and blank text preserve line identity', () {
    expect(pluginDiffLines('', ''), isEmpty);
    final lines = pluginDiffLines('same\n\n', 'same\n\n');
    expect(lines.length, 3);
    expect(lines.map((v) => v.kind), everyElement(PluginDiffKind.context));
    expect(pluginDiffLines(null, 'insert').single.kind, PluginDiffKind.added);
    expect(pluginDiffLines('delete', null).single.kind, PluginDiffKind.removed);
    expect(pluginDiffLines('space ', 'space').map((v) => v.kind), [
      PluginDiffKind.removed,
      PluginDiffKind.added,
    ]);
  });
  test(
    'bounded fallback still represents every exact line without faked context',
    () {
      final a = List.generate(600, (i) => 'old$i').join('\n');
      final b = List.generate(600, (i) => 'new$i').join('\n');
      final lines = pluginDiffLines(a, b);
      expect(lines.length, 1200);
      expect(
        lines.where((v) => v.oldNumber != null).map((v) => v.text).join('\n'),
        a,
      );
      expect(
        lines.where((v) => v.newNumber != null).map((v) => v.text).join('\n'),
        b,
      );
    },
  );
  test('actual v0.8 fixture comparison shows true metadata and unchanged file/schema', () async {
    final repo = DemoPluginCatalogRepository();
    final list = (await repo.page(after: 0, limit: 50)).items;
    final a = (await repo.detail(list[0]))!, b = (await repo.detail(list[1]))!;
    final diff = PluginRevisionDiff.fromDetails(
      a,
      b,
      expectedBefore: list[0],
      expectedAfter: list[1],
    );
    expect(diff.before.contentDigest, list[0].contentDigest);
    expect(diff.after.contentDigest, list[1].contentDigest);
    expect(diff.changedCount, 1);
    expect(
      diff.sections.first.lines.any(
        (v) =>
            v.kind == PluginDiffKind.removed &&
            v.text.contains('Initial synthetic proposal.'),
      ),
      isTrue,
    );
    expect(
      diff.sections.first.lines.any(
        (v) =>
            v.kind == PluginDiffKind.added &&
            v.text.contains('Revised synthetic draft'),
      ),
      isTrue,
    );
    expect(
      diff.sections
          .where((s) => s.kind == PluginDiffSectionKind.document)
          .every((s) => !s.changed),
      isTrue,
    );
    expect(
      diff.sections
          .where((s) => s.kind == PluginDiffSectionKind.schema)
          .every((s) => !s.changed),
      isTrue,
    );
    expect(
      () => PluginRevisionDiff.fromDetails(
        b,
        a,
        expectedBefore: list[1],
        expectedAfter: list[0],
      ),
      throwsA(isA<PluginCatalogFailure>()),
    );
    expect(
      () => PluginRevisionDiff.fromDetails(
        a,
        b,
        expectedBefore: list[1],
        expectedAfter: list[0],
      ),
      throwsA(isA<PluginCatalogFailure>()),
    );
    final c = (await repo.detail(list[2]))!;
    expect(
      () => PluginRevisionDiff.fromDetails(
        a,
        c,
        expectedBefore: list[0],
        expectedAfter: list[2],
      ),
      throwsA(isA<PluginCatalogFailure>()),
    );
  });
  test('verified differing documents and same-capability schema produce exact lines', () {
    final fixture = jsonDecode(pluginCatalogV08Fixture) as Map<String, dynamic>;
    final raw = fixture['details'][0] as Map<String, dynamic>;
    final base = jsonDecode(raw['canonical_content']) as Map<String, dynamic>;
    Object? sorted(Object? obj) => obj is Map<String, dynamic>
        ? {for (final k in obj.keys.toList()..sort()) k: sorted(obj[k])}
        : obj is List
        ? obj.map(sorted).toList()
        : obj;
    (PluginSummary, PluginDetail) detail(
      int rev,
      int maxLength,
      String instruction,
      bool extra,
    ) {
      final doc = jsonDecode(jsonEncode(base)) as Map<String, dynamic>;
      doc['manifest']['revision'] = rev;
      doc['manifest']['actions']['preview']['arguments']['text']['maxLength'] =
          maxLength;
      doc['files'] = {
        'instructions.md': instruction,
        if (extra) 'docs/extra.md': 'new document',
      };
      final canonical = jsonEncode(sorted(doc));
      final digest = sha256.convert(ascii.encode(canonical)).toString();
      final summary = Map<String, dynamic>.from(raw['summary'])
        ..['row_id'] = rev
        ..['content_digest'] = digest
        ..['ref'] = {
          'plugin_id': 'note_outline',
          'version': '1.0.0',
          'revision': rev,
        }
        ..['status'] = 'draft'
        ..['review_requested_at'] = null;
      final expected = PluginSummary.fromProjection(summary);
      return (
        expected,
        PluginDetail.fromProjection({
          'summary': summary,
          'canonical_content': canonical,
          'digest': digest,
        }, expected: expected),
      );
    }

    final a = detail(1, 120, 'alpha\nold\nend', false);
    final b = detail(2, 180, 'alpha\nnew\nend', true);
    final diff = PluginRevisionDiff.fromDetails(
      a.$2,
      b.$2,
      expectedBefore: a.$1,
      expectedAfter: b.$1,
    );
    final schema = diff.sections.singleWhere(
      (s) => s.kind == PluginDiffSectionKind.schema,
    );
    expect(schema.changed, isTrue);
    expect(
      schema.lines.where((v) => v.kind == PluginDiffKind.removed).single.text,
      contains('120'),
    );
    expect(
      schema.lines.where((v) => v.kind == PluginDiffKind.added).single.text,
      contains('180'),
    );
    final doc = diff.sections.singleWhere((s) => s.name == 'instructions.md');
    expect(
      doc.lines.where((v) => v.kind == PluginDiffKind.removed).single.text,
      'old',
    );
    expect(
      doc.lines.where((v) => v.kind == PluginDiffKind.added).single.text,
      'new',
    );
    final extra = diff.sections.singleWhere((s) => s.name == 'docs/extra.md');
    expect(extra.before, isNull);
    expect(extra.lines.single.kind, PluginDiffKind.added);
    expect(
      diff.sections
          .singleWhere((s) => s.kind == PluginDiffSectionKind.capabilities)
          .changed,
      isFalse,
    );
  });
}
