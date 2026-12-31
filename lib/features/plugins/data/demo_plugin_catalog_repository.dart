import 'dart:convert';

import '../domain/plugin_catalog.dart';
import 'plugin_catalog_v08_fixture.dart';

/// The private fixture projection was generated from a disposable SQLite v0.8
/// service with synthetic proof. Nothing connects to Core, disk or the network.
class DemoPluginCatalogRepository implements PluginCatalogRepository {
  DemoPluginCatalogRepository() {
    final fixture = jsonDecode(pluginCatalogV08Fixture) as Map<String, dynamic>;
    if (fixture['source_sha256'] !=
        '0957fc1d45516f64875ffddc6e2c16f76b8ae8e43ed365107dcb2455f8f62f35') {
      throw const PluginCatalogFailure(PluginCatalogFailureKind.mismatch);
    }
    _items = PluginPage.fromProjection(
      fixture['page'],
      after: 0,
      limit: 50,
    ).items;
    final values = fixture['details'] as List;
    if (values.length != _items.length) {
      throw const PluginCatalogFailure(PluginCatalogFailureKind.mismatch);
    }
    for (final value in values) {
      final raw = value as Map<String, dynamic>;
      final ref = PluginSummary.fromProjection(raw['summary']).ref;
      if (_details.containsKey(ref) || !_items.any((item) => item.ref == ref)) {
        throw const PluginCatalogFailure(PluginCatalogFailureKind.mismatch);
      }
      _details[ref] = raw;
    }
  }
  late final List<PluginSummary> _items;
  final _details = <PluginVersion, Map<String, dynamic>>{};

  @override
  Future<PluginPage> page({required int after, required int limit}) async =>
      PluginPage.slice(_items, after: after, limit: limit);

  @override
  Future<PluginDetail?> detail(PluginSummary expected) async {
    final value = _details[expected.ref];
    if (value == null) return null;
    return PluginDetail.fromProjection(value, expected: expected);
  }
}
