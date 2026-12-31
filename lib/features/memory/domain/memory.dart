import 'dart:math' as math;

enum MemoryOrigin { active, passive }

enum MemoryReview { unreviewed, confirmed, corrected }

enum MemoryGroup { workshop, garden, study, archive }

enum MemorySource { explicitDemoRequest, demoInference }

enum MemoryRelation { related, supports, sameTopic }

class MemoryRecord {
  MemoryRecord({
    required this.id,
    required this.fact,
    required this.origin,
    required this.review,
    required this.group,
    required this.source,
    required this.addedAt,
    required List<String> tags,
    this.originalConfidence,
    this.correctedAt,
  }) : tags = List.unmodifiable(tags);
  final String id;
  final String fact;
  final MemoryOrigin origin;
  final MemoryReview review;
  final MemoryGroup group;
  final MemorySource source;
  final DateTime addedAt;
  final DateTime? correctedAt;

  /// Synthetic original inference score, never evidence of current truth.
  final double? originalConfidence;
  final List<String> tags;
}

class MemoryCursor {
  const MemoryCursor(this.addedAt, this.id);
  final DateTime addedAt;
  final String id;
  factory MemoryCursor.of(MemoryRecord record) =>
      MemoryCursor(record.addedAt, record.id);

  /// Newest first, stable ID descending when dates tie.
  int compareTo(MemoryCursor other) {
    final date = other.addedAt.compareTo(addedAt);
    return date != 0 ? date : other.id.compareTo(id);
  }

  @override
  bool operator ==(Object other) =>
      other is MemoryCursor && addedAt == other.addedAt && id == other.id;
  @override
  int get hashCode => Object.hash(addedAt, id);
}

class MemoryPage {
  MemoryPage(List<MemoryRecord> items, this.next)
    : items = List.unmodifiable(items);
  final List<MemoryRecord> items;
  final MemoryCursor? next;
}

class MemoryLink {
  const MemoryLink(this.from, this.to, this.relation);
  final String from;
  final String to;
  final MemoryRelation relation;
  String? other(String id) => id == from
      ? to
      : id == to
      ? from
      : null;
}

class MemoryRelated {
  const MemoryRelated(this.record, this.relation);
  final MemoryRecord record;
  final MemoryRelation relation;
}

class MemoryDetail {
  MemoryDetail(this.record, List<MemoryRelated> related)
    : related = List.unmodifiable(related);
  final MemoryRecord record;
  final List<MemoryRelated> related;
}

class MemorySummary {
  const MemorySummary({
    required this.records,
    required this.groups,
    required this.edges,
  });
  final int records;
  final int groups;
  final int edges;
}

/// Fixture coordinates are manually illustrative; they are not embeddings or
/// a similarity metric. Edges are independent explicit demo relationships.
class MemoryPoint3 {
  const MemoryPoint3(this.x, this.y, this.z);
  final double x, y, z;
}

class MemoryNode {
  const MemoryNode(this.id, this.label, this.group, this.position);
  final String id;
  final String label;
  final MemoryGroup group;
  final MemoryPoint3 position;
}

class MemoryGraph {
  MemoryGraph(List<MemoryNode> nodes, List<MemoryLink> edges)
    : nodes = List.unmodifiable(nodes),
      edges = List.unmodifiable(edges);
  final List<MemoryNode> nodes;
  final List<MemoryLink> edges;
  int get groups => nodes.map((node) => node.group).toSet().length;
}

/// Bounded rotation/zoom and screen-plane translation. Pan is in normalized
/// projection units (relative to a canvas's shortest side), not knowledge
/// coordinates or semantic distance. No animation or automatic motion.
class GraphCamera {
  const GraphCamera({
    this.yaw = 0,
    this.pitch = 0,
    this.zoom = 1,
    this.panX = 0,
    this.panY = 0,
  });
  final double yaw, pitch, zoom, panX, panY;
  static const minZoom = .65, maxZoom = 2.5, maxPan = 5.5;
  double get panLimit => (zoom * 2.2).clamp(0.0, maxPan).toDouble();
  GraphCamera rotate(double yawDelta, double pitchDelta) {
    if (!yawDelta.isFinite || !pitchDelta.isFinite) return this;
    return GraphCamera(
      yaw: (yaw % (2 * math.pi) + yawDelta % (2 * math.pi)) % (2 * math.pi),
      pitch:
          (pitch.clamp(-math.pi / 2, math.pi / 2) +
                  pitchDelta.clamp(-math.pi, math.pi))
              .clamp(-math.pi / 2, math.pi / 2)
              .toDouble(),
      zoom: zoom,
      panX: panX,
      panY: panY,
    );
  }

  GraphCamera withZoom(double value) {
    if (!value.isFinite) return this;
    final next = GraphCamera(
      yaw: yaw,
      pitch: pitch,
      zoom: value.clamp(minZoom, maxZoom).toDouble(),
    );
    return next.withPan(panX, panY);
  }

  GraphCamera withPan(double x, double y) {
    if (!x.isFinite || !y.isFinite) return this;
    return GraphCamera(
      yaw: yaw,
      pitch: pitch,
      zoom: zoom,
      panX: x.clamp(-panLimit, panLimit).toDouble(),
      panY: y.clamp(-panLimit, panLimit).toDouble(),
    );
  }

  GraphCamera panBy(double dx, double dy) {
    if (!dx.isFinite || !dy.isFinite) return this;
    return withPan(
      panX + dx.clamp(-maxPan, maxPan),
      panY + dy.clamp(-maxPan, maxPan),
    );
  }

  /// Keep the point under the pinch/wheel anchor stable, except at bounds.
  GraphCamera zoomAt(double value, double anchorX, double anchorY) {
    if (!value.isFinite ||
        !anchorX.isFinite ||
        !anchorY.isFinite ||
        !zoom.isFinite ||
        zoom <= 0) {
      return this;
    }
    final next = withZoom(value), ratio = next.zoom / zoom;
    return next.withPan(
      anchorX - (anchorX - panX) * ratio,
      anchorY - (anchorY - panY) * ratio,
    );
  }

  GraphCamera centerOn(MemoryPoint3 point) {
    final p = project(point);
    return withPan(-p.x, -p.y);
  }

  MemoryPoint3 project(MemoryPoint3 p) {
    final x = p.x * math.cos(yaw) + p.z * math.sin(yaw);
    final z = -p.x * math.sin(yaw) + p.z * math.cos(yaw);
    final y = p.y * math.cos(pitch) - z * math.sin(pitch);
    final depth = p.y * math.sin(pitch) + z * math.cos(pitch);
    final perspective = 1 / (1 + depth * .18);
    return MemoryPoint3(x * perspective * zoom, y * perspective * zoom, depth);
  }

  @override
  bool operator ==(Object other) =>
      other is GraphCamera &&
      yaw == other.yaw &&
      pitch == other.pitch &&
      zoom == other.zoom &&
      panX == other.panX &&
      panY == other.panY;
  @override
  int get hashCode => Object.hash(yaw, pitch, zoom, panX, panY);
}

class MemoryCorrection {
  MemoryCorrection(this.fact, List<String> tags)
    : tags = List.unmodifiable(tags);
  final String fact;
  final List<String> tags;
  bool get valid =>
      fact.trim().isNotEmpty &&
      fact.trim().length <= 240 &&
      tags.length <= 8 &&
      tags.every((tag) => tag.trim().isNotEmpty && tag.trim().length <= 32) &&
      tags.map((tag) => tag.trim().toLowerCase()).toSet().length == tags.length;
}

/// Demo-only repository. The active/passive provenance survives review and
/// correction. Nothing here reads or changes a real assistant memory.
abstract interface class MemoryDemoRepository {
  MemorySummary summary();
  MemoryPage loadPage({MemoryCursor? before, int limit = 20});
  MemoryDetail detail(String id);
  MemoryGraph graph();
  MemoryRecord confirm(String id);
  MemoryRecord correct(String id, MemoryCorrection correction);
  void forget(String id);
}

class MemoryException implements Exception {
  const MemoryException();
}
