enum OrganizerKind { goal, personalTask, assignment }

enum OrganizerStatus { planned, inProgress, done }

enum OrganizerPriority { low, normal, high }

enum OrganizerChange { created, edited, statusChanged, stepChanged }

class OrganizerStep {
  const OrganizerStep({
    required this.id,
    required this.title,
    this.done = false,
  });
  final String id;
  final String title;
  final bool done;
}

class OrganizerHistoryEntry {
  const OrganizerHistoryEntry(this.change, this.at);
  final OrganizerChange change;
  final DateTime at;
}

/// Demo content only. Goals and items with subtasks have derived progress and
/// status; no independently fabricated progress or completion estimate.
class OrganizerItem {
  OrganizerItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.priority,
    required this.manualStatus,
    this.due,
    this.notes = '',
    List<OrganizerStep> steps = const [],
    List<OrganizerHistoryEntry> history = const [],
  }) : steps = List.unmodifiable(steps),
       history = List.unmodifiable(history);

  final String id;
  final OrganizerKind kind;
  final String title;
  final OrganizerPriority priority;
  final OrganizerStatus manualStatus;
  final DateTime? due;
  final String notes;
  final List<OrganizerStep> steps;
  final List<OrganizerHistoryEntry> history;

  int get completedSteps => steps.where((step) => step.done).length;
  double? get progress => steps.isEmpty ? null : completedSteps / steps.length;
  OrganizerStatus get status => steps.isEmpty
      ? manualStatus
      : completedSteps == steps.length
      ? OrganizerStatus.done
      : completedSteps == 0
      ? OrganizerStatus.planned
      : OrganizerStatus.inProgress;
}

class OrganizerDraft {
  OrganizerDraft({
    required this.kind,
    required this.title,
    this.priority = OrganizerPriority.normal,
    this.status = OrganizerStatus.planned,
    this.due,
    this.notes = '',
    List<String> stepTitles = const [],
  }) : stepTitles = List.unmodifiable(stepTitles);

  final OrganizerKind kind;
  final String title;
  final OrganizerPriority priority;
  final OrganizerStatus status;
  final DateTime? due;
  final String notes;
  final List<String> stepTitles;

  bool get valid {
    final cleaned = stepTitles.map((title) => title.trim()).toList();
    return title.trim().isNotEmpty &&
        title.trim().length <= 120 &&
        notes.length <= 2000 &&
        cleaned.length <= 20 &&
        (kind != OrganizerKind.goal || cleaned.isNotEmpty) &&
        cleaned.every((title) => title.isNotEmpty && title.length <= 120) &&
        cleaned.map((title) => title.toLowerCase()).toSet().length ==
            cleaned.length;
  }
}

/// Explicit local demo contract. A real Core repository requires a separately
/// reviewed write API and owner confirmation; never substitute one here.
abstract interface class OrganizerDemoRepository {
  List<OrganizerItem> load();
  OrganizerItem create(OrganizerDraft draft);
  OrganizerItem edit(String id, OrganizerDraft draft);
  OrganizerItem setStatus(String id, OrganizerStatus status);
  OrganizerItem setStepDone(String id, String stepId, bool done);
}

class OrganizerException implements Exception {
  const OrganizerException();
}
