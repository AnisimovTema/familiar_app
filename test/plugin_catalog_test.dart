import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:familiar/features/plugins/data/demo_plugin_catalog_repository.dart';
import 'package:familiar/features/plugins/data/plugin_catalog_v08_fixture.dart';
import 'package:familiar/features/plugins/domain/plugin_catalog.dart';
import 'package:familiar/features/plugins/presentation/plugin_catalog_bloc.dart';

Map<String, dynamic> fixture() =>
    jsonDecode(pluginCatalogV08Fixture) as Map<String, dynamic>;
Map<String, dynamic> firstDetail() =>
    (fixture()['details'] as List).first as Map<String, dynamic>;
PluginSummary summary(Map<String, dynamic> detail) =>
    PluginSummary.fromProjection(detail['summary']);
Matcher failure(PluginCatalogFailureKind kind) =>
    throwsA(isA<PluginCatalogFailure>().having((v) => v.kind, 'kind', kind));
Map<String, dynamic> replaceContent(
  Map<String, dynamic> detail,
  String content,
) {
  final digest = sha256.convert(ascii.encode(content)).toString();
  return {
    ...detail,
    'canonical_content': content,
    'digest': digest,
    'summary': {
      ...detail['summary'] as Map<String, dynamic>,
      'content_digest': digest,
    },
  };
}

class _ForeignDetailRepository implements PluginCatalogRepository {
  _ForeignDetailRepository(this.foreign);
  final PluginDetail foreign;
  @override
  Future<PluginPage> page({required int after, required int limit}) =>
      const UnavailablePluginCatalogRepository().page(
        after: after,
        limit: limit,
      );
  @override
  Future<PluginDetail?> detail(PluginSummary expected) async => foreign;
}

class _DeferredRepository implements PluginCatalogRepository {
  final pendingPage = Completer<PluginPage>();
  final pendingDetail = Completer<PluginDetail?>();
  @override
  Future<PluginPage> page({required int after, required int limit}) =>
      pendingPage.future;
  @override
  Future<PluginDetail?> detail(PluginSummary expected) => pendingDetail.future;
}

void main() {
  test('actual v0.8 synthetic service projection has exact immutable revisions and no authority', () async {
    final repo = DemoPluginCatalogRepository();
    final first = await repo.page(after: 0, limit: 2);
    expect(first.items.map((v) => v.rowId), [1, 2]);
    expect(first.nextAfter, 2);
    final second = await repo.page(after: first.nextAfter!, limit: 2);
    expect(second.items.single.rowId, 3);
    expect(second.nextAfter, isNull);
    final reviewed = first.items.first, revised = first.items.last;
    expect(reviewed.ref.pluginId, revised.ref.pluginId);
    expect(reviewed.ref.revision, 1);
    expect(revised.ref.revision, 2);
    expect(reviewed.status, PluginDraftStatus.reviewRequested);
    expect(revised.status, PluginDraftStatus.draft);
    expect(reviewed.reviewRequestedAt, isNotNull);
    expect(revised.reviewRequestedAt, isNull);
    expect(reviewed.contentDigest, isNot(revised.contentDigest));
    expect(first.items.every((v) => !v.executable), isTrue);
    expect(second.items.single.submitter, PluginSubmitter.ownerLocal);
    final detail = await repo.detail(reviewed);
    expect(detail, isNotNull);
    expect(detail!.summary.matches(reviewed), isTrue);
    expect(detail.summary.authorClaim, 'Assistessa example');
    expect(detail.summary.submitter, PluginSubmitter.assistessaDraft);
    expect(
      detail.files['instructions.md'],
      contains('Только описание, не исполнение.'),
    );
    expect(detail.actions.single.capability, 'proposed.outline');
    expect(detail.actions.single.arguments['text']!.maxLength, 120);
    expect(() => detail.files['new.md'] = 'bad', throwsUnsupportedError);
    expect(() => detail.actions.clear(), throwsUnsupportedError);
  });
  test('rejects mixed/unknown status, executable, author field forgery and nonmonotone cursor', () {
    final row = firstDetail()['summary'] as Map<String, dynamic>;
    for (final updates in <Map<String, dynamic>>[
      {'executable': true},
      {'status': 'approved'},
      {'submitted_by': 'guest'},
      {'row_id': 0},
      {'review_requested_at': null},
      {
        'capabilities': ['proposed.outline', 'proposed.outline'],
      },
      {
        'permissions': ['anything'],
      },
      {'author_claim': 'bad\u0000'},
    ]) {
      expect(
        () => PluginSummary.fromProjection({...row, ...updates}),
        failure(PluginCatalogFailureKind.malformed),
      );
    }
    final page = fixture()['page'] as Map<String, dynamic>;
    expect(
      () => PluginPage.fromProjection(
        {...page, 'next_after': 1},
        after: 0,
        limit: 3,
      ),
      failure(PluginCatalogFailureKind.malformed),
    );
    expect(
      () => PluginPage.fromProjection(page, after: 1, limit: 3),
      failure(PluginCatalogFailureKind.malformed),
    );
    expect(
      () => PluginPage.fromProjection(page, after: 0, limit: 2),
      failure(PluginCatalogFailureKind.malformed),
    );
  });
  test('rejects content tamper, other exact ref, and even recomputed digest for forbidden schema/path', () {
    final original = firstDetail(), expected = summary(original);
    final content = original['canonical_content'] as String;
    expect(
      () => PluginDetail.fromProjection({
        ...original,
        'canonical_content': '$content ',
      }, expected: expected),
      failure(PluginCatalogFailureKind.mismatch),
    );
    final other = (fixture()['details'] as List)[1] as Map<String, dynamic>;
    expect(
      () => PluginDetail.fromProjection(other, expected: expected),
      failure(PluginCatalogFailureKind.mismatch),
    );
    for (final bad in [
      content.replaceFirst('docs/summary.md', '../summary.md'),
      content.replaceFirst('"dependencies":[]', '"dependencies":["package"]'),
      content.replaceFirst('"maxLength":120', '"maxLength":4001'),
      content.replaceFirst(
        '"maxLength":120',
        '"maxLength":120,"maxLength":120',
      ),
      content.replaceFirst('"maxLength":120', '"maxLength":120.0'),
    ]) {
      final modified = replaceContent(original, bad);
      expect(
        () =>
            PluginDetail.fromProjection(modified, expected: summary(modified)),
        failure(PluginCatalogFailureKind.malformed),
      );
    }
    final foreignCapability = replaceContent(
      original,
      content.replaceFirst('proposed.outline', 'proposed.other'),
    );
    expect(
      () => PluginDetail.fromProjection(
        foreignCapability,
        expected: summary(foreignCapability),
      ),
      failure(PluginCatalogFailureKind.mismatch),
    );
  });
  test(
    'pagination BLoC and unavailable production seam never fallback',
    () async {
      final bloc = PluginCatalogBloc(
        DemoPluginCatalogRepository(),
        pageSize: 1,
      );
      addTearDown(bloc.close);
      var loaded = bloc.stream.firstWhere((v) => v.loaded && !v.loading);
      bloc.add(const PluginCatalogOpened());
      expect((await loaded).items.single.rowId, 1);
      loaded = bloc.stream.firstWhere(
        (v) => v.loaded && !v.loading && v.items.length == 2,
      );
      bloc.add(const PluginCatalogMoreRequested());
      bloc.add(const PluginCatalogMoreRequested());
      expect((await loaded).items.map((v) => v.rowId), [1, 2]);
      loaded = bloc.stream.firstWhere(
        (v) => v.loaded && !v.loading && v.items.length == 3,
      );
      bloc.add(const PluginCatalogMoreRequested());
      expect((await loaded).nextAfter, isNull);
      final unavailable = PluginCatalogBloc(
        const UnavailablePluginCatalogRepository(),
      );
      addTearDown(unavailable.close);
      final denied = unavailable.stream.firstWhere((v) => v.failure != null);
      unavailable.add(const PluginCatalogOpened());
      expect((await denied).failure, PluginCatalogFailureKind.unavailable);
      expect(unavailable.state.items, isEmpty);
    },
  );
  test('detail BLoC fails closed even when injected repository returns another version', () async {
    final repo = DemoPluginCatalogRepository();
    final page = await repo.page(after: 0, limit: 20);
    final foreign = (await repo.detail(page.items[1]))!;
    final bloc = PluginDetailBloc(
      _ForeignDetailRepository(foreign),
      page.items.first,
    );
    addTearDown(bloc.close);
    final denied = bloc.stream.firstWhere((v) => v.failure != null);
    bloc.add(const PluginDetailRequested());
    expect((await denied).failure, PluginCatalogFailureKind.mismatch);
    expect(bloc.state.detail, isNull);
  });
  test('closing catalog/detail drops delayed content without publishing stale state', () async {
    final demo = DemoPluginCatalogRepository();
    final page = await demo.page(after: 0, limit: 20);
    final fixture = _DeferredRepository();
    final list = PluginCatalogBloc(fixture);
    final loading = list.stream.firstWhere((v) => v.loading);
    list.add(const PluginCatalogOpened());
    await loading;
    final closed = list.close();
    fixture.pendingPage.complete(page);
    await closed;
    expect(list.state.items, isEmpty);
    final detail = PluginDetailBloc(fixture, page.items.first);
    final pending = detail.stream.firstWhere((v) => v.loading);
    detail.add(const PluginDetailRequested());
    await pending;
    final detailClosed = detail.close();
    fixture.pendingDetail.complete(await demo.detail(page.items.first));
    await detailClosed;
    expect(detail.state.detail, isNull);
  });
}
