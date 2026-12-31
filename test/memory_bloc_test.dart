import 'dart:math' as math;
import 'package:familiar/features/memory/data/demo_memory_repository.dart';
import 'package:familiar/features/memory/domain/memory.dart';
import 'package:familiar/features/memory/presentation/memory_bloc.dart';
import 'package:familiar/features/memory/presentation/memory_graph_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime(2026, 12, 30, 12);
Future<void> send(MemoryBloc bloc, MemoryEvent event) async {
  bloc.add(event);
  await Future<void>.delayed(Duration.zero);
}

class _CountingRepo extends DemoMemoryRepository {
  _CountingRepo() : super(now: () => now);
  final limits = <int>[];
  int graphCalls = 0, detailCalls = 0;
  @override
  MemoryPage loadPage({MemoryCursor? before, int limit = 20}) {
    limits.add(limit);
    return super.loadPage(before: before, limit: limit);
  }

  @override
  MemoryGraph graph() {
    graphCalls++;
    return super.graph();
  }

  @override
  MemoryDetail detail(String id) {
    detailCalls++;
    return super.detail(id);
  }
}

class _OverlappingRepo extends DemoMemoryRepository {
  MemoryRecord? last;
  @override
  MemoryPage loadPage({MemoryCursor? before, int limit = 20}) {
    if (before == null) {
      final page = super.loadPage(limit: limit);
      last = page.items.last;
      return page;
    }
    final page = super.loadPage(before: before, limit: limit - 1);
    return MemoryPage([last!, ...page.items], page.next);
  }
}

class _BadGraph extends DemoMemoryRepository {
  @override
  MemoryGraph graph() {
    final graph = super.graph();
    return MemoryGraph(graph.nodes, [
      ...graph.edges.skip(1),
      const MemoryLink('wrong', 'absent', MemoryRelation.related),
    ]);
  }
}

class _RepeatedPage extends DemoMemoryRepository {
  MemoryPage? first;
  @override
  MemoryPage loadPage({MemoryCursor? before, int limit = 20}) {
    return first ??= super.loadPage(limit: limit);
  }
}

void main() {
  test('repository paginates 20/20/3 with stable newest-first tie order', () {
    final repo = DemoMemoryRepository(now: () => now);
    final first = repo.loadPage(),
        second = repo.loadPage(before: first.next),
        third = repo.loadPage(before: second.next);
    expect(first.items, hasLength(20));
    expect(second.items, hasLength(20));
    expect(third.items, hasLength(3));
    expect(third.next, isNull);
    final all = [...first.items, ...second.items, ...third.items];
    expect(all.map((row) => row.id).toSet().length, 43);
    for (var i = 1; i < all.length; i++) {
      expect(
        MemoryCursor.of(all[i]).compareTo(MemoryCursor.of(all[i - 1])),
        greaterThan(0),
      );
    }
    expect(repo.summary().records, 43);
  });

  test(
    'active explicit and passive inferred origin independent of review and confidence',
    () {
      final repo = DemoMemoryRepository(now: () => now);
      final active = repo.detail('demo-memory-00').record;
      final passive = repo.detail('demo-memory-01').record;
      expect(active.origin, MemoryOrigin.active);
      expect(active.source, MemorySource.explicitDemoRequest);
      expect(active.review, MemoryReview.unreviewed);
      expect(active.originalConfidence, isNull);
      expect(passive.origin, MemoryOrigin.passive);
      expect(passive.source, MemorySource.demoInference);
      expect(passive.originalConfidence, isNotNull);
      expect(repo.confirm(active.id).review, MemoryReview.confirmed);
      final corrected = repo.correct(
        passive.id,
        MemoryCorrection('Corrected example', ['new tag']),
      );
      expect(corrected.review, MemoryReview.corrected);
      expect(corrected.origin, passive.origin);
      expect(corrected.source, passive.source);
      expect(corrected.addedAt, passive.addedAt);
      expect(corrected.originalConfidence, passive.originalConfidence);
      expect(corrected.correctedAt, now);
      expect(corrected.tags, ['new tag']);
      expect(
        repo.graph().nodes.singleWhere((node) => node.id == passive.id).label,
        'Corrected example',
      );
      expect(
        () => repo.correct(passive.id, MemoryCorrection(' ', [])),
        throwsA(isA<MemoryException>()),
      );
      expect(
        () => repo.correct(passive.id, MemoryCorrection('x', ['tag', ' TAG '])),
        throwsA(isA<MemoryException>()),
      );
    },
  );

  test(
    'forget removes only explicit incident links and keeps pagination cursor usable',
    () {
      final repo = DemoMemoryRepository(now: () => now);
      final before = repo.graph();
      final cursor = repo.loadPage().next!;
      final id = cursor.id;
      final incidents = before.edges
          .where((edge) => edge.other(id) != null)
          .length;
      repo.forget(id);
      final graph = repo.graph();
      expect(graph.nodes.where((node) => node.id == id), isEmpty);
      expect(graph.edges.where((edge) => edge.other(id) != null), isEmpty);
      expect(graph.edges.length, before.edges.length - incidents);
      expect(repo.summary().records, 42);
      expect(repo.summary().edges, graph.edges.length);
      expect(
        repo.loadPage(before: cursor).items.every((row) => row.id != id),
        isTrue,
      );
      expect(() => repo.detail(id), throwsA(isA<MemoryException>()));
    },
  );

  test(
    'initial load requests 20 only, graph/detail lazy, mutations update cached graph and relation counts',
    () async {
      final repo = _CountingRepo(), bloc = MemoryBloc(repo);
      addTearDown(bloc.close);
      await send(bloc, const MemoryStarted());
      expect(repo.limits, [20]);
      expect(repo.graphCalls, 0);
      expect(repo.detailCalls, 0);
      expect(bloc.state.items, hasLength(20));
      await send(bloc, const MemoryMoreRequested());
      expect(bloc.state.items, hasLength(40));
      await send(bloc, const MemoryMoreRequested());
      expect(bloc.state.items, hasLength(43));
      await send(bloc, const MemoryMoreRequested());
      expect(repo.limits, [20, 20, 20]);
      await send(bloc, const MemoryListToggled());
      expect(bloc.state.expanded, isFalse);
      await send(bloc, const MemoryGraphRequested());
      expect(repo.graphCalls, 1);
      await send(bloc, const MemoryNodeSelected('demo-memory-00'));
      expect(bloc.state.selectedId, 'demo-memory-00');
      final edges = bloc.state.graph!.edges.length;
      final related = bloc.state.details['demo-memory-00']!.related.length;
      await send(
        bloc,
        MemoryCorrected(
          'demo-memory-00',
          MemoryCorrection('Updated fixture', ['new']),
        ),
      );
      expect(
        bloc.state.graph!.nodes
            .singleWhere((node) => node.id == 'demo-memory-00')
            .label,
        'Updated fixture',
      );
      await send(
        bloc,
        const MemoryForgotten('demo-memory-00', confirmed: false),
      );
      expect(bloc.state.items, hasLength(43));
      await send(
        bloc,
        const MemoryForgotten('demo-memory-00', confirmed: true),
      );
      expect(bloc.state.items, hasLength(42));
      expect(bloc.state.selectedId, isNull);
      expect(bloc.state.details.containsKey('demo-memory-00'), isFalse);
      expect(bloc.state.graph!.edges.length, edges - related);
      expect(bloc.state.summary.records, 42);
      expect(DemoMemoryRepository().summary().records, 43);
    },
  );

  test('overlapping page IDs dedup without losing stable history', () async {
    final bloc = MemoryBloc(_OverlappingRepo());
    addTearDown(bloc.close);
    await send(bloc, const MemoryStarted());
    await send(bloc, const MemoryMoreRequested());
    expect(bloc.state.items, hasLength(39));
    expect(bloc.state.failed, isFalse);
    await send(bloc, const MemoryMoreRequested());
    expect(bloc.state.items, hasLength(43));
    expect(bloc.state.items.map((row) => row.id).toSet().length, 43);
    expect(bloc.state.next, isNull);
  });

  test('invalid graph is rejected, never paints dangling edges', () async {
    final bloc = MemoryBloc(_BadGraph());
    addTearDown(bloc.close);
    await send(bloc, const MemoryStarted());
    await send(bloc, const MemoryGraphRequested());
    expect(bloc.state.failed, isTrue);
    expect(bloc.state.graph, isNull);
  });

  test(
    'camera bounds and projection/hit testing independent of graph relationships',
    () {
      var camera = const GraphCamera().rotate(100000, 100000).withZoom(100);
      expect(camera.zoom, GraphCamera.maxZoom);
      expect(camera.pitch, lessThanOrEqualTo(math.pi / 2));
      expect(camera.yaw.abs(), lessThanOrEqualTo(2 * math.pi));
      camera = camera.rotate(-1e308, -1e308).withZoom(-10);
      expect(camera.yaw.isFinite, isTrue);
      expect(camera.pitch, greaterThanOrEqualTo(-math.pi / 2));
      expect(camera.zoom, GraphCamera.minZoom);
      final graph = DemoMemoryRepository().graph();
      final nodes = projectGraph(graph, camera, const Size(300, 300));
      expect(nodes, hasLength(graph.nodes.length));
      expect(
        nodes.every(
          (node) => node.center.dx.isFinite && node.center.dy.isFinite,
        ),
        isTrue,
      );
      final first = nodes.first;
      expect(graphHitTest([first], first.center), first.id);
      expect(graphHitTest(nodes, const Offset(-1000, -1000)), isNull);
    },
  );
  test('repeated cursor is rejected without duplicating rows', () async {
    final bloc = MemoryBloc(_RepeatedPage());
    addTearDown(bloc.close);
    await send(bloc, const MemoryStarted());
    final cursor = bloc.state.next;
    await send(bloc, const MemoryMoreRequested());
    expect(bloc.state.failed, isTrue);
    expect(bloc.state.items, hasLength(20));
    expect(bloc.state.next, cursor);
  });

  test('pan is bounded screen translation; anchored zoom and selected center preserve scene geometry', () async {
    const base = GraphCamera();
    final pan = base.panBy(1e308, -1e308);
    expect(pan.panX, pan.panLimit);
    expect(pan.panY, -pan.panLimit);
    expect(pan.panBy(double.nan, 1), pan);
    expect(
      pan.withZoom(GraphCamera.minZoom).panX,
      lessThanOrEqualTo(GraphCamera.minZoom * 2.2),
    );
    final camera = base.rotate(.4, .2).panBy(.15, -.1);
    const anchorX = .3, anchorY = -.2;
    final zoom = camera.zoomAt(1.5, anchorX, anchorY);
    expect(zoom.zoom, 1.5);
    expect((anchorX - camera.panX) * 1.5, closeTo(anchorX - zoom.panX, 1e-8));
    expect((anchorY - camera.panY) * 1.5, closeTo(anchorY - zoom.panY, 1e-8));
    final graph = DemoMemoryRepository().graph();
    final point = graph.nodes.first;
    final centered = zoom.centerOn(point.position);
    final projected = projectGraph(graph, centered, const Size(360, 300));
    expect(
      projected.firstWhere((v) => v.id == point.id).center.dx,
      closeTo(180, 1e-8),
    );
    expect(
      projected.firstWhere((v) => v.id == point.id).center.dy,
      closeTo(150, 1e-8),
    );
    expect(centered.yaw, zoom.yaw);
    expect(centered.pitch, zoom.pitch);
    expect(centered.zoom, zoom.zoom);
    final unpanned = projectGraph(graph, camera, const Size(360, 300));
    final shifted = projectGraph(
      graph,
      camera.panBy(.25, .2),
      const Size(360, 300),
    );
    for (final node in unpanned) {
      final other = shifted.firstWhere((v) => v.id == node.id);
      expect(other.center.dx - node.center.dx, closeTo(30, 1e-8));
      expect(other.center.dy - node.center.dy, closeTo(24, 1e-8));
      expect(other.depth, node.depth);
    }
    final bloc = MemoryBloc(DemoMemoryRepository());
    addTearDown(bloc.close);
    await send(bloc, MemoryCameraChanged(centered));
    expect(bloc.state.camera, centered);
    await send(bloc, const MemoryCameraChanged(GraphCamera(panX: double.nan)));
    expect(bloc.state.failed, isTrue);
    expect(bloc.state.camera, centered);
  });
}
