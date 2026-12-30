import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/development.dart';

sealed class DevelopmentEvent {
  const DevelopmentEvent();
}

class DevelopmentStarted extends DevelopmentEvent {
  const DevelopmentStarted();
}

class SkillFilterChanged extends DevelopmentEvent {
  const SkillFilterChanged(this.status);
  final SkillStatus? status;
}

class SkillArchiveFilterChanged extends DevelopmentEvent {
  const SkillArchiveFilterChanged(this.archived);
  final bool archived;
}

class SkillImported extends DevelopmentEvent {
  const SkillImported(this.draft);
  final SkillDraft draft;
}

class SkillRevisionSaved extends DevelopmentEvent {
  const SkillRevisionSaved(this.id, this.draft);
  final String id;
  final SkillDraft draft;
}

class SkillLearningStarted extends DevelopmentEvent {
  const SkillLearningStarted(this.id);
  final String id;
}

class SkillReviewSubmitted extends DevelopmentEvent {
  const SkillReviewSubmitted(this.id, this.versionId);
  final String id, versionId;
}

class SkillReviewDecided extends DevelopmentEvent {
  const SkillReviewDecided(
    this.id,
    this.versionId, {
    required this.approve,
    this.note = '',
  });
  final String id, versionId, note;
  final bool approve;
}

class SkillDisabled extends DevelopmentEvent {
  const SkillDisabled(this.id);
  final String id;
}

class SkillArchived extends DevelopmentEvent {
  const SkillArchived(this.id);
  final String id;
}

class SkillRestored extends DevelopmentEvent {
  const SkillRestored(this.id);
  final String id;
}

class TrainingFilterChanged extends DevelopmentEvent {
  const TrainingFilterChanged(this.status);
  final TrainingStatus? status;
}

class TrainingCreated extends DevelopmentEvent {
  const TrainingCreated(this.draft);
  final TrainingDraft draft;
}

class TrainingEdited extends DevelopmentEvent {
  const TrainingEdited(this.id, this.draft);
  final String id;
  final TrainingDraft draft;
}

class TrainingTransitioned extends DevelopmentEvent {
  const TrainingTransitioned(this.id, this.status);
  final String id;
  final TrainingStatus status;
}

class DevelopmentState {
  DevelopmentState({
    List<SkillRecord> skills = const [],
    List<TrainingRecord> training = const [],
    this.skillFilter,
    this.trainingFilter,
    this.archivedOnly = false,
    this.failed = false,
  }) : skills = List.unmodifiable(skills),
       training = List.unmodifiable(training);
  final List<SkillRecord> skills;
  final List<TrainingRecord> training;
  final SkillStatus? skillFilter;
  final TrainingStatus? trainingFilter;
  final bool archivedOnly, failed;
  SkillRecord? skill(String id) {
    for (final item in skills) {
      if (item.id == id) return item;
    }
    return null;
  }

  TrainingRecord? entry(String id) {
    for (final item in training) {
      if (item.id == id) return item;
    }
    return null;
  }

  int skillCount(SkillStatus status) =>
      skills.where((item) => !item.archived && item.status == status).length;
  int trainingCount(TrainingStatus status) =>
      training.where((item) => item.status == status).length;
  List<SkillRecord> get visibleSkills =>
      skills
          .where(
            (item) =>
                item.archived == archivedOnly &&
                (skillFilter == null || item.status == skillFilter),
          )
          .toList()
        ..sort((a, b) {
          final status = a.status.index.compareTo(b.status.index);
          return status == 0 ? a.id.compareTo(b.id) : status;
        });
  List<TrainingRecord> get visibleTraining =>
      training
          .where(
            (item) => trainingFilter == null || item.status == trainingFilter,
          )
          .toList()
        ..sort((a, b) {
          final status = a.status.index.compareTo(b.status.index);
          return status == 0 ? a.id.compareTo(b.id) : status;
        });
  DevelopmentState copyWith({
    List<SkillRecord>? skills,
    List<TrainingRecord>? training,
    SkillStatus? skillFilter,
    bool clearSkillFilter = false,
    TrainingStatus? trainingFilter,
    bool clearTrainingFilter = false,
    bool? archivedOnly,
    bool? failed,
  }) => DevelopmentState(
    skills: skills ?? this.skills,
    training: training ?? this.training,
    skillFilter: clearSkillFilter ? null : skillFilter ?? this.skillFilter,
    trainingFilter: clearTrainingFilter
        ? null
        : trainingFilter ?? this.trainingFilter,
    archivedOnly: archivedOnly ?? this.archivedOnly,
    failed: failed ?? this.failed,
  );
}

class DevelopmentBloc extends Bloc<DevelopmentEvent, DevelopmentState> {
  DevelopmentBloc(this._repository) : super(DevelopmentState()) {
    on<DevelopmentEvent>(_handle);
  }
  final DevelopmentDemoRepository _repository;

  void _handle(DevelopmentEvent event, Emitter<DevelopmentState> emit) {
    try {
      switch (event) {
        case DevelopmentStarted():
          break;
        case SkillFilterChanged(:final status):
          emit(
            state.copyWith(
              skillFilter: status,
              clearSkillFilter: status == null,
              failed: false,
            ),
          );
          return;
        case SkillArchiveFilterChanged(:final archived):
          emit(
            state.copyWith(
              archivedOnly: archived,
              clearSkillFilter: true,
              failed: false,
            ),
          );
          return;
        case TrainingFilterChanged(:final status):
          emit(
            state.copyWith(
              trainingFilter: status,
              clearTrainingFilter: status == null,
              failed: false,
            ),
          );
          return;
        case SkillImported(:final draft):
          _repository.importDraft(draft);
        case SkillRevisionSaved(:final id, :final draft):
          _repository.saveRevision(id, draft);
        case SkillLearningStarted(:final id):
          _repository.startLearning(id);
        case SkillReviewSubmitted(:final id, :final versionId):
          _repository.submitReview(id, versionId);
        case SkillReviewDecided(
          :final id,
          :final versionId,
          :final approve,
          :final note,
        ):
          _repository.decideReview(id, versionId, approve: approve, note: note);
        case SkillDisabled(:final id):
          _repository.disable(id);
        case SkillArchived(:final id):
          _repository.archive(id);
        case SkillRestored(:final id):
          _repository.restore(id);
        case TrainingCreated(:final draft):
          _repository.createTraining(draft);
        case TrainingEdited(:final id, :final draft):
          _repository.editTraining(id, draft);
        case TrainingTransitioned(:final id, :final status):
          _repository.transitionTraining(id, status);
      }
      final skills = _repository.skills(), training = _repository.training();
      final ids = {for (final item in skills) item.id};
      if (ids.length != skills.length ||
          skills.any((item) => !_validSkill(item)) ||
          training.map((item) => item.id).toSet().length != training.length ||
          training.any(
            (item) =>
                !TrainingDraft(
                  title: item.title,
                  objective: item.objective,
                  materials: item.materials,
                  practice: item.practice,
                  check: item.check,
                  results: item.results,
                ).valid ||
                (item.resultSkillId != null &&
                    !ids.contains(item.resultSkillId)),
          )) {
        throw const DevelopmentException();
      }
      emit(state.copyWith(skills: skills, training: training, failed: false));
    } on DevelopmentException {
      emit(state.copyWith(failed: true));
    }
  }

  bool _validSkill(SkillRecord item) {
    if (item.id.isEmpty ||
        item.versions.isEmpty ||
        !item.originalAuthor.valid ||
        item.usageCount < 0 ||
        (item.usageCount == 0) != (item.lastUsed == null) ||
        (item.archived && item.status != SkillStatus.disabled)) {
      return false;
    }
    final versions = item.versions;
    if (versions.map((v) => v.id).toSet().length != versions.length ||
        versions.first.author.kind != item.originalAuthor.kind ||
        versions.first.author.otherName != item.originalAuthor.otherName) {
      return false;
    }
    for (var i = 0; i < versions.length; i++) {
      final v = versions[i];
      if (v.number != i + 1 ||
          !SkillDraft(
            title: item.title,
            text: v.text,
            author: v.author,
            note: v.note,
          ).valid) {
        return false;
      }
      final decided =
          v.review == SkillVersionReview.approved ||
          v.review == SkillVersionReview.rejected;
      if ((decided && (v.reviewedAt == null || v.reviewedBy == null)) ||
          (!decided &&
              (v.reviewedAt != null ||
                  v.reviewedBy != null ||
                  v.reviewNote != null)) ||
          v.reviewedBy?.valid == false ||
          (v.reviewedBy != null &&
              v.reviewedBy!.kind != SkillAuthorKind.owner) ||
          (v.reviewedAt != null && v.reviewedAt!.isBefore(v.createdAt))) {
        return false;
      }
      if (i != versions.length - 1 && v.review == SkillVersionReview.pending) {
        return false;
      }
    }
    if (item.approvedVersionId != null &&
        !versions.any(
          (v) =>
              v.id == item.approvedVersionId &&
              v.review == SkillVersionReview.approved,
        )) {
      return false;
    }
    return switch (item.status) {
      SkillStatus.planned => item.current.review == SkillVersionReview.draft,
      SkillStatus.learning =>
        item.current.review == SkillVersionReview.draft ||
            item.current.review == SkillVersionReview.rejected,
      SkillStatus.review => item.current.review == SkillVersionReview.pending,
      SkillStatus.approved => item.currentLocallyApproved,
      SkillStatus.disabled => true,
    };
  }
}
