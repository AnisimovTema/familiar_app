import 'dart:math' as math;
import '../domain/memory.dart';

/// Synthetic facts about imaginary example projects, not the account owner.
class DemoMemoryRepository implements MemoryDemoRepository {
  DemoMemoryRepository({DateTime Function()? now, bool russian = false})
    : _now = now ?? DateTime.now {
    final at = _now().toLocal();
    final examples = russian
        ? const [
            'Картонный макет',
            'Условный чертёж',
            'Деревянная полка',
            'Демо-контейнер',
            'Садовый план',
            'Схема клумбы',
            'Учебный росток',
            'Образец семян',
            'Конспект примера',
            'Учебная карточка',
            'Пробный урок',
            'Словарь примера',
            'Архив черновиков',
            'Макет страницы',
            'Пример файла',
            'Учебный каталог',
          ]
        : const [
            'Cardboard model',
            'Example drawing',
            'Wooden shelf',
            'Demo container',
            'Garden plan',
            'Flower bed sketch',
            'Practice seedling',
            'Sample seeds',
            'Example notes',
            'Study card',
            'Practice lesson',
            'Example glossary',
            'Draft archive',
            'Page mock-up',
            'Example file',
            'Practice catalog',
          ];
    final tags = russian
        ? const ['мастерская', 'сад', 'учёба', 'архив']
        : const ['workshop', 'garden', 'study', 'archive'];
    for (var i = 0; i < 43; i++) {
      final group = MemoryGroup.values[i % 4];
      final sample = examples[group.index * 4 + (i ~/ 4) % 4];
      final origin = (i + i ~/ 4).isEven
          ? MemoryOrigin.active
          : MemoryOrigin.passive;
      final id = 'demo-memory-${i.toString().padLeft(2, '0')}';
      _records[id] = MemoryRecord(
        id: id,
        fact: russian
            ? '$sample: условный факт №${i + 1}.'
            : '$sample: synthetic fact ${i + 1}.',
        origin: origin,
        review: i % 3 == 0 ? MemoryReview.unreviewed : MemoryReview.confirmed,
        group: group,
        source: origin == MemoryOrigin.active
            ? MemorySource.explicitDemoRequest
            : MemorySource.demoInference,
        addedAt: at.subtract(Duration(hours: i ~/ 2)),
        tags: [tags[group.index], russian ? 'пример' : 'example'],
        originalConfidence: origin == MemoryOrigin.passive
            ? .6 + (i % 4) * .08
            : null,
      );
      // Deterministic fictional cluster layout, NOT vector-space distance.
      final theta = group.index * math.pi / 2;
      final angle = (i ~/ 4) * 2.399963;
      _positions[id] = MemoryPoint3(
        math.cos(theta) * .57 + math.cos(angle) * .24,
        math.sin(theta) * .57 + math.sin(angle) * .24,
        ((i ~/ 4) % 5 - 2) * .24,
      );
    }
    void edge(int a, int b, MemoryRelation relation) {
      String id(int n) => 'demo-memory-${n.toString().padLeft(2, '0')}';
      _links.add(MemoryLink(id(a), id(b), relation));
    }

    // Explicit fixture edges, independent from visual distance. Several
    // clusters and cross-cluster links; isolated nodes intentionally remain.
    for (var i = 0; i < 36; i += 4) {
      edge(i, i + 4, MemoryRelation.sameTopic);
      edge(i + 1, i + 5, MemoryRelation.related);
      if (i < 28) edge(i + 2, i + 6, MemoryRelation.supports);
    }
    edge(0, 5, MemoryRelation.related);
    edge(1, 10, MemoryRelation.supports);
    edge(2, 15, MemoryRelation.related);
    edge(7, 12, MemoryRelation.related);
  }
  final DateTime Function() _now;
  final _records = <String, MemoryRecord>{};
  final _positions = <String, MemoryPoint3>{};
  final _links = <MemoryLink>[];
  MemoryRecord _require(String id) =>
      _records[id] ?? (throw const MemoryException());

  @override
  MemorySummary summary() => MemorySummary(
    records: _records.length,
    groups: _records.values.map((row) => row.group).toSet().length,
    edges: _links.length,
  );

  @override
  MemoryPage loadPage({MemoryCursor? before, int limit = 20}) {
    if (limit < 1 || limit > 20 || (before != null && before.id.isEmpty)) {
      throw const MemoryException();
    }
    final ordered =
        _records.values
            .where(
              (record) =>
                  before == null ||
                  MemoryCursor.of(record).compareTo(before) > 0,
            )
            .toList()
          ..sort((a, b) => MemoryCursor.of(a).compareTo(MemoryCursor.of(b)));
    final page = ordered.take(limit).toList();
    return MemoryPage(
      page,
      ordered.length > page.length ? MemoryCursor.of(page.last) : null,
    );
  }

  @override
  MemoryDetail detail(String id) {
    final record = _require(id);
    return MemoryDetail(record, [
      for (final edge in _links)
        if (edge.other(id) != null)
          MemoryRelated(_require(edge.other(id)!), edge.relation),
    ]);
  }

  @override
  MemoryGraph graph() => MemoryGraph([
    for (final record in _records.values)
      MemoryNode(record.id, record.fact, record.group, _positions[record.id]!),
  ], _links);

  @override
  MemoryRecord confirm(String id) {
    final record = _require(id);
    if (record.review != MemoryReview.unreviewed) return record;
    final result = _copy(record, review: MemoryReview.confirmed);
    _records[id] = result;
    return result;
  }

  @override
  MemoryRecord correct(String id, MemoryCorrection correction) {
    if (!correction.valid) throw const MemoryException();
    final record = _require(id);
    final result = _copy(
      record,
      review: MemoryReview.corrected,
      fact: correction.fact.trim(),
      tags: correction.tags.map((tag) => tag.trim()).toList(),
      correctedAt: _now().toLocal(),
    );
    _records[id] = result;
    return result;
  }

  @override
  void forget(String id) {
    _require(id);
    _records.remove(id);
    _positions.remove(id);
    _links.removeWhere((edge) => edge.from == id || edge.to == id);
  }

  MemoryRecord _copy(
    MemoryRecord record, {
    required MemoryReview review,
    String? fact,
    List<String>? tags,
    DateTime? correctedAt,
  }) => MemoryRecord(
    id: record.id,
    fact: fact ?? record.fact,
    origin: record.origin,
    review: review,
    group: record.group,
    source: record.source,
    addedAt: record.addedAt,
    tags: tags ?? record.tags,
    originalConfidence: record.originalConfidence,
    correctedAt: correctedAt ?? record.correctedAt,
  );
}
