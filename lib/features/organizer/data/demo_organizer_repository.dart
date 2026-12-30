import '../domain/organizer.dart';

/// One instance per AuthGate session; all state is volatile and synthetic.
class DemoOrganizerRepository implements OrganizerDemoRepository {
  DemoOrganizerRepository({DateTime Function()? now, bool russian = false})
    : _now = now ?? DateTime.now {
    final at = _now();
    String tr(String en, String ru) => russian ? ru : en;
    final items = [
      OrganizerItem(
        id: 'demo-goal-1',
        kind: OrganizerKind.goal,
        title: tr('Prepare a demo project', 'Подготовить демо-проект'),
        priority: OrganizerPriority.high,
        manualStatus: OrganizerStatus.planned,
        notes: tr(
          'Synthetic plan with independently checkable steps.',
          'Демонстрационный план с отдельными этапами.',
        ),
        due: DateTime(at.year, at.month, at.day + 3),
        steps: [
          OrganizerStep(
            id: 'demo-step-1',
            title: tr('Outline', 'Составить план'),
            done: true,
          ),
          OrganizerStep(
            id: 'demo-step-2',
            title: tr('Review sample materials', 'Изучить примеры'),
          ),
          OrganizerStep(
            id: 'demo-step-3',
            title: tr('Prepare draft', 'Подготовить черновик'),
          ),
        ],
        history: [OrganizerHistoryEntry(OrganizerChange.created, at)],
      ),
      OrganizerItem(
        id: 'demo-task-1',
        kind: OrganizerKind.personalTask,
        title: tr('Organize a shelf', 'Разобрать полку'),
        priority: OrganizerPriority.normal,
        manualStatus: OrganizerStatus.planned,
        due: DateTime(at.year, at.month, at.day),
        notes: tr('Example of a personal task.', 'Пример личной задачи.'),
        history: [OrganizerHistoryEntry(OrganizerChange.created, at)],
      ),
      OrganizerItem(
        id: 'demo-task-2',
        kind: OrganizerKind.personalTask,
        title: tr('Choose a notebook', 'Выбрать блокнот'),
        priority: OrganizerPriority.low,
        manualStatus: OrganizerStatus.done,
        history: [OrganizerHistoryEntry(OrganizerChange.created, at)],
      ),
      OrganizerItem(
        id: 'demo-assignment-1',
        kind: OrganizerKind.assignment,
        title: tr('Review a sample document', 'Проверить пример документа'),
        priority: OrganizerPriority.high,
        manualStatus: OrganizerStatus.inProgress,
        notes: tr(
          'Example assignment only. Assistessa is not doing this work.',
          'Пример поручения. Ассистесса не выполняет эту работу.',
        ),
        history: [OrganizerHistoryEntry(OrganizerChange.created, at)],
      ),
    ];
    _items.addEntries(items.map((item) => MapEntry(item.id, item)));
  }

  final DateTime Function() _now;
  final _items = <String, OrganizerItem>{};
  int _next = 0;
  static const maxItems = 100;

  String _id() => 'local-demo-${++_next}';
  OrganizerItem _require(String id) =>
      _items[id] ?? (throw const OrganizerException());

  @override
  List<OrganizerItem> load() => List.unmodifiable(_items.values);

  @override
  OrganizerItem create(OrganizerDraft draft) {
    if (!draft.valid || _items.length >= maxItems) {
      throw const OrganizerException();
    }
    final item = OrganizerItem(
      id: _id(),
      kind: draft.kind,
      title: draft.title.trim(),
      priority: draft.priority,
      manualStatus: draft.status,
      due: draft.due,
      notes: draft.notes,
      steps: [
        for (final title in draft.stepTitles)
          OrganizerStep(id: _id(), title: title.trim()),
      ],
      history: [OrganizerHistoryEntry(OrganizerChange.created, _now())],
    );
    _items[item.id] = item;
    return item;
  }

  @override
  OrganizerItem edit(String id, OrganizerDraft draft) {
    final item = _require(id);
    if (!draft.valid || item.kind != draft.kind) {
      throw const OrganizerException();
    }
    // Unchanged named steps retain identity/completion; edited text represents
    // a new step and cannot inherit completion from an unrelated old step.
    final previous = {for (final step in item.steps) step.title: step};
    return _save(
      OrganizerItem(
        id: id,
        kind: item.kind,
        title: draft.title.trim(),
        priority: draft.priority,
        manualStatus: draft.status,
        due: draft.due,
        notes: draft.notes,
        steps: [
          for (final title in draft.stepTitles)
            previous[title.trim()] ??
                OrganizerStep(id: _id(), title: title.trim()),
        ],
        history: _history(item, OrganizerChange.edited),
      ),
    );
  }

  @override
  OrganizerItem setStatus(String id, OrganizerStatus status) {
    final item = _require(id);
    if (item.steps.isNotEmpty) throw const OrganizerException();
    if (item.status == status) return item;
    return _save(
      _update(
        item,
        manualStatus: status,
        change: OrganizerChange.statusChanged,
      ),
    );
  }

  @override
  OrganizerItem setStepDone(String id, String stepId, bool done) {
    final item = _require(id);
    if (!item.steps.any((step) => step.id == stepId)) {
      throw const OrganizerException();
    }
    if (item.steps.firstWhere((step) => step.id == stepId).done == done) {
      return item;
    }
    return _save(
      _update(
        item,
        steps: [
          for (final step in item.steps)
            if (step.id == stepId)
              OrganizerStep(id: step.id, title: step.title, done: done)
            else
              step,
        ],
        change: OrganizerChange.stepChanged,
      ),
    );
  }

  List<OrganizerHistoryEntry> _history(
    OrganizerItem item,
    OrganizerChange change,
  ) {
    final entries = [...item.history, OrganizerHistoryEntry(change, _now())];
    return entries.length > 100
        ? entries.sublist(entries.length - 100)
        : entries;
  }

  OrganizerItem _update(
    OrganizerItem item, {
    OrganizerStatus? manualStatus,
    List<OrganizerStep>? steps,
    required OrganizerChange change,
  }) => OrganizerItem(
    id: item.id,
    kind: item.kind,
    title: item.title,
    priority: item.priority,
    manualStatus: manualStatus ?? item.manualStatus,
    due: item.due,
    notes: item.notes,
    steps: steps ?? item.steps,
    history: _history(item, change),
  );

  OrganizerItem _save(OrganizerItem item) {
    _items[item.id] = item;
    return item;
  }
}
