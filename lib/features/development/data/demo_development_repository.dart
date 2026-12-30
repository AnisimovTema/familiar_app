import '../domain/development.dart';

/// Fresh session-local demo library and distinct training queue. The version
/// text is immutable and is never executed, parsed as tools or sent anywhere.
class DemoDevelopmentRepository implements DevelopmentDemoRepository {
  DemoDevelopmentRepository({DateTime Function()? now, bool russian = false})
    : _now = now ?? DateTime.now {
    final at = _now().toLocal();
    String tr(String en, String ru) => russian ? ru : en;
    final titles = [
      tr('Example outline', 'Пример плана'),
      tr('Example source review', 'Пример проверки источника'),
      tr('Example note summary', 'Пример конспекта'),
      tr('Example draft review', 'Пример проверки черновика'),
      tr('Example archived routine', 'Пример архивного сценария'),
    ];
    final authors = [
      const SkillAuthor(SkillAuthorKind.owner),
      const SkillAuthor(SkillAuthorKind.eva),
      const SkillAuthor(SkillAuthorKind.assistessa),
      const SkillAuthor(SkillAuthorKind.other, otherName: 'Fixture author'),
      const SkillAuthor(SkillAuthorKind.eva),
    ];
    for (var i = 0; i < SkillStatus.values.length; i++) {
      final status = SkillStatus.values[i];
      final id = 'demo-skill-${i + 1}';
      final version = SkillVersion(
        id: '$id-v1',
        number: 1,
        author: authors[i],
        text: fixtureText(russian: russian),
        createdAt: at.subtract(Duration(days: 5 - i)),
        note: tr(
          'Synthetic initial version',
          'Демонстрационная начальная версия',
        ),
        review: status == SkillStatus.approved
            ? SkillVersionReview.approved
            : status == SkillStatus.review
            ? SkillVersionReview.pending
            : SkillVersionReview.draft,
        reviewedAt: status == SkillStatus.approved ? at : null,
        reviewedBy: status == SkillStatus.approved
            ? const SkillAuthor(SkillAuthorKind.owner)
            : null,
        reviewNote: status == SkillStatus.approved
            ? tr('Demo review only', 'Только демо-проверка')
            : null,
      );
      _skills[id] = SkillRecord(
        id: id,
        title: titles[i],
        originalAuthor: authors[i],
        status: status,
        versions: [version],
        approvedVersionId: status == SkillStatus.approved ? version.id : null,
        usageCount: status == SkillStatus.approved ? 3 : 0,
        lastUsed: status == SkillStatus.approved
            ? at.subtract(const Duration(days: 1))
            : null,
      );
    }
    final learning = [
      (
        TrainingStatus.planned,
        tr('Practice structured note', 'Практика структурированной заметки'),
        'demo-skill-1',
      ),
      (
        TrainingStatus.inProgress,
        tr('Practice source review', 'Практика проверки источника'),
        'demo-skill-2',
      ),
      (
        TrainingStatus.paused,
        tr('Practice a short summary', 'Практика краткого конспекта'),
        null,
      ),
      (
        TrainingStatus.review,
        tr('Check draft quality', 'Проверить качество черновика'),
        'demo-skill-3',
      ),
      (
        TrainingStatus.completed,
        tr('Review a sample outline', 'Проверить пример плана'),
        'demo-skill-4',
      ),
    ];
    for (var i = 0; i < learning.length; i++) {
      final entry = learning[i];
      final id = 'demo-training-${i + 1}';
      _training[id] = TrainingRecord(
        id: id,
        title: entry.$2,
        objective: tr(
          'Learn the synthetic scenario and verify a reproducible result.',
          'Изучить условный сценарий и проверить воспроизводимый результат.',
        ),
        materials: tr(
          'Example material; no real user files.',
          'Демо-материал; без реальных файлов пользователя.',
        ),
        practice: tr(
          'Practice on a fictional note.',
          'Практика на условной заметке.',
        ),
        check: tr(
          'Check output against the example.',
          'Сверить результат с образцом.',
        ),
        results: entry.$1 == TrainingStatus.planned
            ? ''
            : tr('Synthetic result only.', 'Только условный результат.'),
        status: entry.$1,
        resultSkillId: entry.$3,
        history: [
          TrainingHistory(
            TrainingChange.created,
            at.subtract(const Duration(days: 2)),
          ),
          if (entry.$1 != TrainingStatus.planned)
            TrainingHistory(
              TrainingChange.started,
              at.subtract(const Duration(days: 1)),
            ),
          if (entry.$1 == TrainingStatus.paused)
            TrainingHistory(TrainingChange.paused, at),
          if (entry.$1 == TrainingStatus.review ||
              entry.$1 == TrainingStatus.completed)
            TrainingHistory(TrainingChange.submitted, at),
          if (entry.$1 == TrainingStatus.completed)
            TrainingHistory(TrainingChange.completed, at),
        ],
      );
    }
  }

  static String fixtureText({bool russian = false}) => russian
      ? '# Назначение\nСоставить демонстрационный план.\n\n## Алгоритм\n- Прочитать условный пример.\n- Подготовить три пункта.\n\n## Инструменты\n tools: none\n\n## Ограничения\n actions: disabled\n\n## Проверка\n- Сверить пункты с образцом.\n'
      : '# Purpose\nCreate a synthetic outline.\n\n## Workflow\n- Read a fictional example.\n- Prepare three points.\n\n## Tools\n tools: none\n\n## Constraints\n actions: disabled\n\n## Check\n- Compare against the example.\n';

  final DateTime Function() _now;
  final _skills = <String, SkillRecord>{};
  final _training = <String, TrainingRecord>{};
  int _next = 0;
  static const maxSkills = 60, maxTraining = 50, maxVersions = 20;
  DateTime get _at => _now().toLocal();
  String _id(String type) => 'local-$type-${++_next}';
  SkillRecord _skill(String id) =>
      _skills[id] ?? (throw const DevelopmentException());
  TrainingRecord _entry(String id) =>
      _training[id] ?? (throw const DevelopmentException());
  @override
  List<SkillRecord> skills() => List.unmodifiable(_skills.values);
  @override
  List<TrainingRecord> training() => List.unmodifiable(_training.values);

  SkillVersion _draftVersion(String id, int number, SkillDraft draft) =>
      SkillVersion(
        id: '$id-v$number',
        number: number,
        text: draft.text,
        author: draft.author,
        createdAt: _at,
        note: draft.note.trim(),
        review: SkillVersionReview.draft,
      );

  @override
  SkillRecord importDraft(SkillDraft draft) {
    if (!draft.valid || _skills.length >= maxSkills) {
      throw const DevelopmentException();
    }
    final id = _id('skill');
    return _save(
      SkillRecord(
        id: id,
        title: draft.title.trim(),
        originalAuthor: draft.author,
        status: SkillStatus.planned,
        versions: [_draftVersion(id, 1, draft)],
      ),
    );
  }

  @override
  SkillRecord saveRevision(String id, SkillDraft draft) {
    final item = _skill(id);
    if (!draft.valid || item.archived || item.versions.length >= maxVersions) {
      throw const DevelopmentException();
    }
    // Never implicitly approve or activate an edited version. Previous
    // approved pointer remains historical; current status is learning.
    return _save(
      _copy(
        item,
        title: draft.title.trim(),
        status: SkillStatus.learning,
        versions: [
          for (final version in item.versions)
            if (version.id == item.current.id &&
                version.review == SkillVersionReview.pending)
              _review(version, SkillVersionReview.superseded)
            else
              version,
          _draftVersion(id, item.current.number + 1, draft),
        ],
      ),
    );
  }

  @override
  SkillRecord startLearning(String id) {
    final item = _skill(id);
    if (item.archived || item.status != SkillStatus.planned) {
      throw const DevelopmentException();
    }
    return _save(_copy(item, status: SkillStatus.learning));
  }

  @override
  SkillRecord submitReview(String id, String versionId) {
    final item = _skill(id);
    if (item.archived ||
        item.current.id != versionId ||
        item.current.review != SkillVersionReview.draft ||
        (item.status != SkillStatus.planned &&
            item.status != SkillStatus.learning)) {
      throw const DevelopmentException();
    }
    return _save(
      _copy(
        item,
        status: SkillStatus.review,
        versions: [
          ...item.versions.take(item.versions.length - 1),
          _review(item.current, SkillVersionReview.pending),
        ],
      ),
    );
  }

  @override
  SkillRecord decideReview(
    String id,
    String versionId, {
    required bool approve,
    String note = '',
  }) {
    final item = _skill(id);
    if (item.archived ||
        item.status != SkillStatus.review ||
        item.current.id != versionId ||
        item.current.review != SkillVersionReview.pending ||
        note.length > 400) {
      throw const DevelopmentException();
    }
    final version = _review(
      item.current,
      approve ? SkillVersionReview.approved : SkillVersionReview.rejected,
      note: note,
    );
    return _save(
      _copy(
        item,
        status: approve ? SkillStatus.approved : SkillStatus.learning,
        versions: [...item.versions.take(item.versions.length - 1), version],
        approvedVersionId: approve ? version.id : null,
      ),
    );
  }

  SkillVersion _review(
    SkillVersion v,
    SkillVersionReview review, {
    String? note,
  }) => SkillVersion(
    id: v.id,
    number: v.number,
    text: v.text,
    author: v.author,
    createdAt: v.createdAt,
    note: v.note,
    review: review,
    reviewedAt: note == null ? null : _at,
    reviewedBy: note == null ? null : const SkillAuthor(SkillAuthorKind.owner),
    reviewNote: note,
  );

  @override
  SkillRecord disable(String id) {
    final item = _skill(id);
    if (item.archived) throw const DevelopmentException();
    return _save(_copy(item, status: SkillStatus.disabled));
  }

  @override
  SkillRecord archive(String id) {
    final item = _skill(id);
    if (item.status != SkillStatus.disabled || item.archived) {
      throw const DevelopmentException();
    }
    return _save(_copy(item, archived: true));
  }

  @override
  SkillRecord restore(String id) {
    final item = _skill(id);
    if (!item.archived || item.status != SkillStatus.disabled) {
      throw const DevelopmentException();
    }
    return _save(_copy(item, archived: false));
  }

  SkillRecord _copy(
    SkillRecord item, {
    String? title,
    SkillStatus? status,
    List<SkillVersion>? versions,
    String? approvedVersionId,
    bool? archived,
  }) => SkillRecord(
    id: item.id,
    title: title ?? item.title,
    originalAuthor: item.originalAuthor,
    status: status ?? item.status,
    versions: versions ?? item.versions,
    approvedVersionId: approvedVersionId ?? item.approvedVersionId,
    usageCount: item.usageCount,
    lastUsed: item.lastUsed,
    archived: archived ?? item.archived,
  );
  SkillRecord _save(SkillRecord item) {
    _skills[item.id] = item;
    return item;
  }

  void _validateTraining(TrainingDraft draft, {String? historicalLink}) {
    if (!draft.valid) throw const DevelopmentException();
    final linked = draft.resultSkillId;
    if (linked != null &&
        (_skills[linked] == null ||
            (_skills[linked]!.archived && linked != historicalLink))) {
      throw const DevelopmentException();
    }
  }

  @override
  TrainingRecord createTraining(TrainingDraft draft) {
    _validateTraining(draft);
    if (_training.length >= maxTraining) throw const DevelopmentException();
    final id = _id('training');
    return _saveTraining(
      _fromDraft(id, draft, TrainingStatus.planned, [
        TrainingHistory(TrainingChange.created, _at),
      ]),
    );
  }

  @override
  TrainingRecord editTraining(String id, TrainingDraft draft) {
    final item = _entry(id);
    if (item.status == TrainingStatus.completed ||
        item.status == TrainingStatus.review) {
      throw const DevelopmentException();
    }
    _validateTraining(draft, historicalLink: item.resultSkillId);
    return _saveTraining(
      _fromDraft(id, draft, item.status, _history(item, TrainingChange.edited)),
    );
  }

  @override
  TrainingRecord transitionTraining(String id, TrainingStatus next) {
    final item = _entry(id);
    final change = switch ((item.status, next)) {
      (TrainingStatus.planned, TrainingStatus.inProgress) =>
        TrainingChange.started,
      (TrainingStatus.inProgress, TrainingStatus.paused) =>
        TrainingChange.paused,
      (TrainingStatus.paused, TrainingStatus.inProgress) =>
        TrainingChange.resumed,
      (TrainingStatus.inProgress, TrainingStatus.review) =>
        TrainingChange.submitted,
      (TrainingStatus.review, TrainingStatus.inProgress) =>
        TrainingChange.returned,
      (TrainingStatus.review, TrainingStatus.completed) =>
        TrainingChange.completed,
      _ => throw const DevelopmentException(),
    };
    final draft = TrainingDraft(
      title: item.title,
      objective: item.objective,
      materials: item.materials,
      practice: item.practice,
      check: item.check,
      results: item.results,
      resultSkillId: item.resultSkillId,
    );
    if ((next == TrainingStatus.review || next == TrainingStatus.completed) &&
        !draft.readyForReview) {
      throw const DevelopmentException();
    }
    // Completion changes only training metadata. It cannot change a skill's
    // review, approved version or usage count.
    return _saveTraining(_fromDraft(id, draft, next, _history(item, change)));
  }

  List<TrainingHistory> _history(TrainingRecord item, TrainingChange change) {
    final history = [...item.history, TrainingHistory(change, _at)];
    return history.length > 100
        ? history.sublist(history.length - 100)
        : history;
  }

  TrainingRecord _fromDraft(
    String id,
    TrainingDraft draft,
    TrainingStatus status,
    List<TrainingHistory> history,
  ) => TrainingRecord(
    id: id,
    title: draft.title.trim(),
    objective: draft.objective.trim(),
    materials: draft.materials,
    practice: draft.practice,
    check: draft.check,
    results: draft.results,
    resultSkillId: draft.resultSkillId,
    status: status,
    history: history,
  );
  TrainingRecord _saveTraining(TrainingRecord record) {
    _training[record.id] = record;
    return record;
  }
}
