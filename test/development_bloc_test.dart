import 'package:familiar/features/development/data/demo_development_repository.dart';
import 'package:familiar/features/development/domain/development.dart';
import 'package:familiar/features/development/presentation/development_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime(2026, 12, 30, 12);
const owner = SkillAuthor(SkillAuthorKind.owner),
    eva = SkillAuthor(SkillAuthorKind.eva),
    assistessa = SkillAuthor(SkillAuthorKind.assistessa);
SkillDraft draft(
  String text, {
  SkillAuthor author = owner,
  String title = 'Synthetic skill',
}) => SkillDraft(
  title: title,
  text: text,
  author: author,
  note: 'Fixture version note',
);
Future<void> send(DevelopmentBloc bloc, DevelopmentEvent event) async {
  bloc.add(event);
  await Future<void>.delayed(Duration.zero);
}

class _DuplicateRepo extends DemoDevelopmentRepository {
  @override
  List<SkillRecord> skills() => [...super.skills(), super.skills().first];
}

void main() {
  test(
    'fixture status counts, authors and usage metadata without execution',
    () {
      final repo = DemoDevelopmentRepository(now: () => now);
      expect(
        repo.skills().map((item) => item.status).toSet(),
        SkillStatus.values.toSet(),
      );
      expect(
        repo.skills().map((item) => item.originalAuthor.kind).toSet(),
        SkillAuthorKind.values.toSet(),
      );
      final approved = repo.skills().singleWhere(
        (item) => item.status == SkillStatus.approved,
      );
      expect(approved.currentLocallyApproved, isTrue);
      expect(approved.usageCount, 3);
      expect(approved.lastUsed, isNotNull);
      expect(
        repo.training().map((entry) => entry.status).toSet(),
        TrainingStatus.values.toSet(),
      );
    },
  );

  test(
    'import exact text, explicit review exact version, edited version never inherits approval',
    () {
      final repo = DemoDevelopmentRepository(now: () => now);
      const input = '  # Heading\n tools: none\n  ';
      final skill = repo.importDraft(draft(input, author: assistessa));
      expect(skill.status, SkillStatus.planned);
      expect(skill.current.review, SkillVersionReview.draft);
      expect(skill.current.text, input);
      expect(skill.originalAuthor.kind, SkillAuthorKind.assistessa);
      expect(skill.currentLocallyApproved, isFalse);
      expect(
        () => repo.decideReview(skill.id, skill.current.id, approve: true),
        throwsA(isA<DevelopmentException>()),
      );
      repo.startLearning(skill.id);
      expect(
        () => repo.submitReview(skill.id, 'wrong-version'),
        throwsA(isA<DevelopmentException>()),
      );
      final submitted = repo.submitReview(skill.id, skill.current.id);
      expect(submitted.status, SkillStatus.review);
      expect(submitted.current.review, SkillVersionReview.pending);
      final approved = repo.decideReview(
        skill.id,
        skill.current.id,
        approve: true,
        note: 'Approved example',
      );
      expect(approved.currentLocallyApproved, isTrue);
      expect(approved.current.reviewedBy!.kind, SkillAuthorKind.owner);
      expect(approved.current.reviewedAt, now);
      expect(approved.current.reviewNote, 'Approved example');
      final revision = repo.saveRevision(
        skill.id,
        draft('Updated', author: eva),
      );
      expect(revision.status, SkillStatus.learning);
      expect(revision.current.id, isNot(approved.current.id));
      expect(revision.current.review, SkillVersionReview.draft);
      expect(revision.approvedVersionId, approved.current.id);
      expect(revision.currentLocallyApproved, isFalse);
      expect(revision.originalAuthor.kind, SkillAuthorKind.assistessa);
      expect(revision.current.author.kind, SkillAuthorKind.eva);
      expect(revision.versions.first.text, input);
      expect(revision.exportVersion(revision.versions.first.id).text, input);
      expect(revision.exportVersion(revision.current.id).text, 'Updated');
      expect(
        () => repo.decideReview(skill.id, approved.current.id, approve: true),
        throwsA(isA<DevelopmentException>()),
      );
      expect(revision.usageCount, 0);
    },
  );

  test(
    'superseded pending review cannot be accepted, rejection requires a new draft',
    () {
      final repo = DemoDevelopmentRepository(now: () => now);
      final item = repo.importDraft(draft('First'));
      repo.submitReview(item.id, item.current.id);
      final second = repo.saveRevision(item.id, draft('Second', author: eva));
      expect(second.versions.first.review, SkillVersionReview.superseded);
      expect(
        () => repo.decideReview(item.id, item.current.id, approve: true),
        throwsA(isA<DevelopmentException>()),
      );
      repo.submitReview(item.id, second.current.id);
      final rejected = repo.decideReview(
        item.id,
        second.current.id,
        approve: false,
        note: 'Needs changes',
      );
      expect(rejected.status, SkillStatus.learning);
      expect(rejected.current.review, SkillVersionReview.rejected);
      expect(rejected.current.reviewNote, 'Needs changes');
      expect(
        () => repo.submitReview(item.id, second.current.id),
        throwsA(isA<DevelopmentException>()),
      );
      final third = repo.saveRevision(item.id, draft('Third'));
      repo.submitReview(item.id, third.current.id);
      expect(
        repo
            .decideReview(item.id, third.current.id, approve: true)
            .approvedVersionId,
        third.current.id,
      );
    },
  );

  test(
    'disable archive restore never activates and history/export unchanged',
    () {
      final repo = DemoDevelopmentRepository(now: () => now);
      final item = repo.skills().singleWhere(
        (row) => row.status == SkillStatus.approved,
      );
      expect(() => repo.archive(item.id), throwsA(isA<DevelopmentException>()));
      final disabled = repo.disable(item.id);
      expect(disabled.currentLocallyApproved, isFalse);
      final archived = repo.archive(item.id);
      expect(archived.archived, isTrue);
      expect(
        () => repo.saveRevision(item.id, draft('Bad')),
        throwsA(isA<DevelopmentException>()),
      );
      expect(archived.exportVersion(item.current.id).text, item.current.text);
      final restored = repo.restore(item.id);
      expect(restored.status, SkillStatus.disabled);
      expect(restored.currentLocallyApproved, isFalse);
      final draftRevision = repo.saveRevision(item.id, draft('New draft'));
      expect(draftRevision.status, SkillStatus.learning);
      expect(draftRevision.currentLocallyApproved, isFalse);
      expect(draftRevision.usageCount, item.usageCount);
    },
  );

  test('invalid author/title/text and version bounds, no partial write', () {
    final repo = DemoDevelopmentRepository(now: () => now);
    final initial = repo.skills().length;
    for (final invalid in [
      draft(' '),
      draft('Valid', title: ' '),
      draft('x' * 16001),
      draft('Valid', author: const SkillAuthor(SkillAuthorKind.other)),
      draft(
        'Valid',
        author: const SkillAuthor(SkillAuthorKind.eva, otherName: 'Unexpected'),
      ),
    ]) {
      expect(
        () => repo.importDraft(invalid),
        throwsA(isA<DevelopmentException>()),
      );
    }
    expect(repo.skills(), hasLength(initial));
    final item = repo.importDraft(draft('First'));
    for (var i = 1; i < DemoDevelopmentRepository.maxVersions; i++) {
      repo.saveRevision(item.id, draft('Revision $i'));
    }
    expect(
      () => repo.saveRevision(item.id, draft('Too many')),
      throwsA(isA<DevelopmentException>()),
    );
    expect(
      repo.skills().singleWhere((row) => row.id == item.id).versions,
      hasLength(DemoDevelopmentRepository.maxVersions),
    );
  });

  test(
    'training pause/resume/check/review/completion cannot change linked skill approval',
    () {
      final repo = DemoDevelopmentRepository(now: () => now);
      final skill = repo.skills().first;
      final entry = repo.createTraining(
        TrainingDraft(
          title: 'Learn',
          objective: 'Objective',
          resultSkillId: skill.id,
        ),
      );
      expect(entry.status, TrainingStatus.planned);
      expect(
        () => repo.transitionTraining(entry.id, TrainingStatus.completed),
        throwsA(isA<DevelopmentException>()),
      );
      repo.transitionTraining(entry.id, TrainingStatus.inProgress);
      repo.transitionTraining(entry.id, TrainingStatus.paused);
      repo.transitionTraining(entry.id, TrainingStatus.inProgress);
      expect(
        () => repo.transitionTraining(entry.id, TrainingStatus.review),
        throwsA(isA<DevelopmentException>()),
      );
      final draft = TrainingDraft(
        title: 'Learn revised',
        objective: 'Objective',
        materials: 'Materials',
        practice: 'Practice',
        check: 'Checks',
        results: 'Result',
        resultSkillId: skill.id,
      );
      repo.editTraining(entry.id, draft);
      repo.transitionTraining(entry.id, TrainingStatus.review);
      expect(
        () => repo.editTraining(entry.id, draft),
        throwsA(isA<DevelopmentException>()),
      );
      repo.transitionTraining(entry.id, TrainingStatus.inProgress);
      repo.transitionTraining(entry.id, TrainingStatus.review);
      final completed = repo.transitionTraining(
        entry.id,
        TrainingStatus.completed,
      );
      expect(completed.resultSkillId, skill.id);
      expect(completed.history.map((change) => change.change), [
        TrainingChange.created,
        TrainingChange.started,
        TrainingChange.paused,
        TrainingChange.resumed,
        TrainingChange.edited,
        TrainingChange.submitted,
        TrainingChange.returned,
        TrainingChange.submitted,
        TrainingChange.completed,
      ]);
      final untouched = repo.skills().singleWhere((row) => row.id == skill.id);
      expect(untouched.status, skill.status);
      expect(untouched.approvedVersionId, skill.approvedVersionId);
      expect(untouched.usageCount, skill.usageCount);
    },
  );

  test(
    'training cannot link missing or newly archived skill; historical links stay',
    () {
      final repo = DemoDevelopmentRepository(now: () => now);
      expect(
        () => repo.createTraining(
          const TrainingDraft(
            title: 'No',
            objective: 'No',
            resultSkillId: 'wrong',
          ),
        ),
        throwsA(isA<DevelopmentException>()),
      );
      final linked = repo.skills().first;
      final entry = repo.createTraining(
        TrainingDraft(
          title: 'Plan',
          objective: 'Objective',
          resultSkillId: linked.id,
        ),
      );
      repo.disable(linked.id);
      repo.archive(linked.id);
      expect(
        () => repo.createTraining(
          TrainingDraft(
            title: 'No',
            objective: 'Objective',
            resultSkillId: linked.id,
          ),
        ),
        throwsA(isA<DevelopmentException>()),
      );
      expect(
        repo
            .editTraining(
              entry.id,
              TrainingDraft(
                title: 'Edited',
                objective: 'Objective',
                resultSkillId: linked.id,
              ),
            )
            .resultSkillId,
        linked.id,
      );
    },
  );

  test(
    'BLoC counts, filters, exact version enforcement, session isolation and fail-closed duplicate IDs',
    () async {
      final bloc = DevelopmentBloc(DemoDevelopmentRepository(now: () => now));
      addTearDown(bloc.close);
      await send(bloc, const DevelopmentStarted());
      expect(bloc.state.skillCount(SkillStatus.review), 1);
      expect(bloc.state.trainingCount(TrainingStatus.inProgress), 1);
      await send(bloc, const SkillFilterChanged(SkillStatus.approved));
      expect(bloc.state.visibleSkills.single.id, 'demo-skill-4');
      await send(bloc, const SkillFilterChanged(null));
      await send(bloc, SkillImported(draft('New')));
      final item = bloc.state.skills.singleWhere(
        (row) => row.id.startsWith('local-skill'),
      );
      await send(bloc, SkillReviewDecided(item.id, 'stale', approve: true));
      expect(bloc.state.failed, isTrue);
      expect(bloc.state.skill(item.id)!.currentLocallyApproved, isFalse);
      await send(bloc, SkillReviewSubmitted(item.id, item.current.id));
      await send(
        bloc,
        SkillReviewDecided(item.id, item.current.id, approve: true),
      );
      expect(bloc.state.skill(item.id)!.currentLocallyApproved, isTrue);
      await send(bloc, SkillDisabled(item.id));
      await send(bloc, SkillArchived(item.id));
      await send(bloc, const SkillArchiveFilterChanged(true));
      expect(bloc.state.visibleSkills.single.id, item.id);
      await send(bloc, const TrainingFilterChanged(TrainingStatus.paused));
      expect(bloc.state.visibleTraining.single.status, TrainingStatus.paused);
      expect(
        DemoDevelopmentRepository().skills().any((row) => row.id == item.id),
        isFalse,
      );
      final duplicate = DevelopmentBloc(_DuplicateRepo());
      addTearDown(duplicate.close);
      await send(duplicate, const DevelopmentStarted());
      expect(duplicate.state.failed, isTrue);
      expect(duplicate.state.skills, isEmpty);
    },
  );
}
