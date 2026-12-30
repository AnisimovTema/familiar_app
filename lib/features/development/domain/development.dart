enum SkillStatus { planned, learning, review, approved, disabled }

enum SkillVersionReview { draft, pending, approved, rejected, superseded }

enum SkillAuthorKind { owner, eva, assistessa, other }

class SkillAuthor {
  const SkillAuthor(this.kind, {this.otherName});
  final SkillAuthorKind kind;
  final String? otherName;
  bool get valid => kind == SkillAuthorKind.other
      ? otherName != null &&
            otherName!.trim().isNotEmpty &&
            otherName!.length <= 60
      : otherName == null;
}

class SkillVersion {
  const SkillVersion({
    required this.id,
    required this.number,
    required this.text,
    required this.author,
    required this.createdAt,
    required this.note,
    required this.review,
    this.reviewedAt,
    this.reviewedBy,
    this.reviewNote,
  });
  final String id;
  final int number;
  final String text;
  final SkillAuthor author;
  final DateTime createdAt;
  final String note;
  final SkillVersionReview review;
  final DateTime? reviewedAt;
  final SkillAuthor? reviewedBy;
  final String? reviewNote;
}

class SkillRecord {
  SkillRecord({
    required this.id,
    required this.title,
    required this.originalAuthor,
    required this.status,
    required List<SkillVersion> versions,
    this.approvedVersionId,
    this.usageCount = 0,
    this.lastUsed,
    this.archived = false,
  }) : versions = List.unmodifiable(versions);
  final String id;
  final String title;
  final SkillAuthor originalAuthor;
  final SkillStatus status;
  final List<SkillVersion> versions;
  final String? approvedVersionId;
  final int usageCount;
  final DateTime? lastUsed;
  final bool archived;
  SkillVersion get current => versions.last;
  SkillExportDocument exportVersion(String versionId) {
    for (final version in versions) {
      if (version.id == versionId) {
        return SkillExportDocument(id, version.id, title, version.text);
      }
    }
    throw const DevelopmentException();
  }

  // Metadata only: no runnable skill or activation path exists in this demo.
  bool get currentLocallyApproved =>
      status == SkillStatus.approved &&
      !archived &&
      current.id == approvedVersionId &&
      current.review == SkillVersionReview.approved;
}

/// Exact local text preview; no filesystem or external share operation.
class SkillExportDocument {
  const SkillExportDocument(
    this.skillId,
    this.versionId,
    this.title,
    this.text,
  );
  final String skillId, versionId, title, text;
}

class SkillDraft {
  const SkillDraft({
    required this.title,
    required this.text,
    required this.author,
    this.note = '',
  });
  final String title;
  final String text;
  final SkillAuthor author;
  final String note;
  bool get valid =>
      title.trim().isNotEmpty &&
      title.trim().length <= 120 &&
      text.trim().isNotEmpty &&
      text.length <= 16000 &&
      author.valid &&
      note.length <= 400;
}

enum TrainingStatus { planned, inProgress, paused, review, completed }

enum TrainingChange {
  created,
  edited,
  started,
  paused,
  resumed,
  submitted,
  returned,
  completed,
}

class TrainingHistory {
  const TrainingHistory(this.change, this.at);
  final TrainingChange change;
  final DateTime at;
}

class TrainingRecord {
  TrainingRecord({
    required this.id,
    required this.title,
    required this.objective,
    required this.materials,
    required this.practice,
    required this.check,
    required this.results,
    required this.status,
    this.resultSkillId,
    required List<TrainingHistory> history,
  }) : history = List.unmodifiable(history);
  final String id, title, objective, materials, practice, check, results;
  final TrainingStatus status;
  final String? resultSkillId;
  final List<TrainingHistory> history;
}

class TrainingDraft {
  const TrainingDraft({
    required this.title,
    required this.objective,
    this.materials = '',
    this.practice = '',
    this.check = '',
    this.results = '',
    this.resultSkillId,
  });
  final String title, objective, materials, practice, check, results;
  final String? resultSkillId;
  bool get valid =>
      title.trim().isNotEmpty &&
      title.trim().length <= 120 &&
      objective.trim().isNotEmpty &&
      objective.length <= 2000 &&
      [
        materials,
        practice,
        check,
        results,
      ].every((field) => field.length <= 2000);
  bool get readyForReview =>
      practice.trim().isNotEmpty &&
      check.trim().isNotEmpty &&
      results.trim().isNotEmpty;
}

/// Only synthetic local review metadata. No runtime, tool invocation, network,
/// shared file or automatic activation exists in this interface.
abstract interface class DevelopmentDemoRepository {
  List<SkillRecord> skills();
  List<TrainingRecord> training();
  SkillRecord importDraft(SkillDraft draft);
  SkillRecord saveRevision(String id, SkillDraft draft);
  SkillRecord startLearning(String id);
  SkillRecord submitReview(String id, String versionId);
  SkillRecord decideReview(
    String id,
    String versionId, {
    required bool approve,
    String note = '',
  });
  SkillRecord disable(String id);
  SkillRecord archive(String id);
  SkillRecord restore(String id);
  TrainingRecord createTraining(TrainingDraft draft);
  TrainingRecord editTraining(String id, TrainingDraft draft);
  TrainingRecord transitionTraining(String id, TrainingStatus next);
}

class DevelopmentException implements Exception {
  const DevelopmentException();
}
