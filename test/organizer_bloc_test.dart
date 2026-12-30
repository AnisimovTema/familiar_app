import 'package:familiar/features/organizer/data/demo_organizer_repository.dart';
import 'package:familiar/features/organizer/domain/organizer.dart';
import 'package:familiar/features/organizer/presentation/organizer_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> send(OrganizerBloc bloc, OrganizerEvent event) async {
  bloc.add(event);
  await Future<void>.delayed(Duration.zero);
}

class _Duplicates extends DemoOrganizerRepository {
  @override
  List<OrganizerItem> load() => [...super.load(), super.load().first];
}

void main() {
  test('goal belongs to Assistessa, tasks to user, assignments distinct', () {
    final repo = DemoOrganizerRepository(now: () => DateTime(2026, 12, 30));
    final items = repo.load();
    expect(
      items.where((item) => item.kind == OrganizerKind.goal),
      hasLength(1),
    );
    expect(
      items.where((item) => item.kind == OrganizerKind.personalTask),
      hasLength(2),
    );
    expect(
      items.where((item) => item.kind == OrganizerKind.assignment),
      hasLength(1),
    );
    expect(items.map((item) => item.id).toSet().length, items.length);
    final goal = items.first;
    expect(goal.progress, closeTo(1 / 3, .00001));
    expect(goal.status, OrganizerStatus.inProgress);
    expect(
      () => repo.setStatus(goal.id, OrganizerStatus.done),
      throwsA(isA<OrganizerException>()),
    );
    final changed = repo.setStepDone(goal.id, 'demo-step-2', true);
    expect(changed.progress, closeTo(2 / 3, .00001));
    expect(
      repo.setStepDone(goal.id, 'demo-step-3', true).status,
      OrganizerStatus.done,
    );
    expect(
      repo.setStepDone(goal.id, 'demo-step-1', false).status,
      OrganizerStatus.inProgress,
    );
    expect(
      () => repo.setStepDone(goal.id, 'wrong-id', true),
      throwsA(isA<OrganizerException>()),
    );
  });

  test(
    'validation, edit preserves unchanged step identities and never changes kind',
    () {
      final repo = DemoOrganizerRepository();
      expect(
        () => repo.create(
          OrganizerDraft(kind: OrganizerKind.goal, title: 'Goal'),
        ),
        throwsA(isA<OrganizerException>()),
      );
      expect(
        () => repo.create(
          OrganizerDraft(kind: OrganizerKind.personalTask, title: '  '),
        ),
        throwsA(isA<OrganizerException>()),
      );
      expect(
        () => repo.create(
          OrganizerDraft(
            kind: OrganizerKind.goal,
            title: 'Duplicate',
            stepTitles: ['same', ' SAME '],
          ),
        ),
        throwsA(isA<OrganizerException>()),
      );
      final goal = repo.create(
        OrganizerDraft(
          kind: OrganizerKind.goal,
          title: 'Local goal',
          stepTitles: ['First', 'Second'],
        ),
      );
      final marked = repo.setStepDone(goal.id, goal.steps.first.id, true);
      final edited = repo.edit(
        goal.id,
        OrganizerDraft(
          kind: OrganizerKind.goal,
          title: 'Edited',
          stepTitles: ['First', 'New second'],
          notes: 'Local note',
        ),
      );
      expect(edited.id, goal.id);
      expect(edited.steps.first.id, marked.steps.first.id);
      expect(edited.steps.first.done, isTrue);
      expect(edited.steps.last.id, isNot(marked.steps.last.id));
      expect(edited.steps.last.done, isFalse);
      expect(edited.history.map((entry) => entry.change), [
        OrganizerChange.created,
        OrganizerChange.stepChanged,
        OrganizerChange.edited,
      ]);
      expect(
        () => repo.edit(
          goal.id,
          OrganizerDraft(
            kind: OrganizerKind.personalTask,
            title: 'Wrong scope',
          ),
        ),
        throwsA(isA<OrganizerException>()),
      );
      expect(repo.load().where((item) => item.id == goal.id), hasLength(1));
    },
  );

  test(
    'repository cap and fresh session isolate local writes, repeated completion idempotent',
    () {
      final repo = DemoOrganizerRepository();
      final task = repo.create(
        OrganizerDraft(kind: OrganizerKind.personalTask, title: 'Local only'),
      );
      final done = repo.setStatus(task.id, OrganizerStatus.done);
      expect(
        repo.setStatus(task.id, OrganizerStatus.done).history.length,
        done.history.length,
      );
      for (
        var i = repo.load().length;
        i < DemoOrganizerRepository.maxItems;
        i++
      ) {
        repo.create(
          OrganizerDraft(kind: OrganizerKind.assignment, title: 'Example'),
        );
      }
      expect(repo.load().length, DemoOrganizerRepository.maxItems);
      expect(
        () => repo.create(
          OrganizerDraft(kind: OrganizerKind.assignment, title: 'Too many'),
        ),
        throwsA(isA<OrganizerException>()),
      );
      expect(
        DemoOrganizerRepository().load().any((item) => item.id == task.id),
        isFalse,
      );
    },
  );

  test(
    'BLoC group filtering, collapse, local creation/edit/check and exact IDs',
    () async {
      final bloc = OrganizerBloc(DemoOrganizerRepository());
      addTearDown(bloc.close);
      await send(bloc, const OrganizerStarted());
      expect(bloc.state.items, hasLength(4));
      await send(bloc, const OrganizerFilterChanged(OrganizerStatus.done));
      expect(
        bloc.state.forKind(OrganizerKind.personalTask).single.id,
        'demo-task-2',
      );
      expect(bloc.state.forKind(OrganizerKind.goal), isEmpty);
      await send(bloc, const OrganizerFilterChanged(null));
      await send(bloc, const OrganizerGroupToggled(OrganizerKind.assignment));
      expect(bloc.state.collapsed, contains(OrganizerKind.assignment));
      await send(bloc, const OrganizerStepsToggled('demo-goal-1'));
      expect(bloc.state.expandedSteps, contains('demo-goal-1'));
      await send(
        bloc,
        OrganizerCreated(
          OrganizerDraft(kind: OrganizerKind.personalTask, title: 'Mine'),
        ),
      );
      final item = bloc.state.items.singleWhere((item) => item.title == 'Mine');
      await send(
        bloc,
        OrganizerEdited(
          item.id,
          OrganizerDraft(
            kind: OrganizerKind.personalTask,
            title: 'Mine edited',
          ),
        ),
      );
      await send(bloc, OrganizerStatusChanged(item.id, OrganizerStatus.done));
      expect(bloc.state.find(item.id)!.title, 'Mine edited');
      expect(bloc.state.find(item.id)!.status, OrganizerStatus.done);
      expect(
        bloc.state
            .forKind(OrganizerKind.personalTask)
            .where((row) => row.id == item.id),
        hasLength(1),
      );
      await send(
        bloc,
        const OrganizerStatusChanged('wrong-id', OrganizerStatus.done),
      );
      expect(bloc.state.failed, isTrue);
      expect(bloc.state.items, hasLength(5));
    },
  );

  test(
    'duplicate repository IDs fail closed without rendering duplicated entries',
    () async {
      final bloc = OrganizerBloc(_Duplicates());
      addTearDown(bloc.close);
      await send(bloc, const OrganizerStarted());
      expect(bloc.state.failed, isTrue);
      expect(bloc.state.items, isEmpty);
    },
  );
}
