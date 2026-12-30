import 'dart:async';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/project_organizer/data/mobile_project_organizer_fixture_repository.dart';
import 'package:familiar/features/project_organizer/domain/project_organizer_read.dart';

const scope = ProjectOrganizerScope(101),
    foreignScope = ProjectOrganizerScope(102);
const goalId = '10000000000000000000000000000000',
    taskId = '20000000000000000000000000000000',
    secondTaskId = '30000000000000000000000000000000',
    stepId = '40000000000000000000000000000000',
    foreignId = '50000000000000000000000000000000';
const stamp = '2026-12-30T08:00:00.000000+00:00';
const goalKey = (kind: ProjectOrganizerKind.goal, id: goalId),
    taskKey = (kind: ProjectOrganizerKind.task, id: taskId);
Map<String, dynamic> progress({
  int todo = 0,
  int doing = 0,
  int blocked = 0,
  int done = 0,
  int cancelled = 0,
}) {
  final total = todo + doing + blocked + done + cancelled,
      included = total - cancelled;
  return {
    'todo': todo,
    'doing': doing,
    'blocked': blocked,
    'done': done,
    'cancelled': cancelled,
    'total': total,
    'included': included,
    'percent': included == 0 ? 0.0 : ((10000 * done / included).round() / 100),
  };
}

Map<String, dynamic> row(
  ProjectOrganizerKind kind,
  String id, {
  Map<String, dynamic> overrides = const {},
}) => {
  'project_id': scope.projectId,
  'kind': kind.name,
  'id': id,
  'ref': projectOrganizerRef(kind, id),
  'title': switch (kind) {
    ProjectOrganizerKind.goal => 'Synthetic project goal',
    ProjectOrganizerKind.task => 'Duplicate task title',
    ProjectOrganizerKind.subtask => 'Synthetic step',
  },
  'state': kind == ProjectOrganizerKind.goal
      ? 'active'
      : id == taskId
      ? 'todo'
      : 'done',
  'rev': 1,
  'creator': 'owner-local',
  'created_at': stamp,
  'updated_at': stamp,
  'scope': 'project',
  'capability': 'project.organizer.read',
  if (kind == ProjectOrganizerKind.subtask) ...{
    'task_id': taskId,
    'inherited_assignee': 'assistant',
    'parent_rev': 1,
  } else ...{
    'assignee': id == taskId ? 'assistant' : 'user',
    'progress': kind == ProjectOrganizerKind.goal
        ? progress(todo: 1, done: 1)
        : id == taskId
        ? progress(done: 1)
        : progress(),
    if (kind == ProjectOrganizerKind.task) 'goal_id': goalId,
  },
  ...overrides,
};
Map<String, dynamic> page(
  ProjectOrganizerFixtureCall call,
  List<Map<String, dynamic>> rows, {
  String? next,
}) => {
  'project_id': call.scope.projectId,
  'kind': call.kind.name,
  'items': rows,
  'limit': call.limit,
  'has_more': next != null,
  'next_cursor': next,
};
ProjectOrganizerFixtureTarget target() =>
    ProjectOrganizerFixtureTarget.fromFixtureMetadata({
      'project_id': scope.projectId,
      'capability': 'project.organizer.read',
      'read': true,
      'write': false,
      'grant_after_exchange': true,
    });

class FixtureProjectWire {
  FixtureProjectWire() {
    repository = MobileProjectOrganizerFixtureRepository(
      target: target(),
      wire: (call) {
        calls.add(call);
        return responder?.call(call) ?? respond(call);
      },
      sessionCurrent: () => current,
      sessionInvalidations: invalidations.stream,
    );
  }
  bool current = true, denied = false;
  final calls = <ProjectOrganizerFixtureCall>[];
  final invalidations = StreamController<void>.broadcast(sync: true);
  late final MobileProjectOrganizerFixtureRepository repository;
  Future<Map<String, dynamic>> Function(ProjectOrganizerFixtureCall)? responder;
  Future<Map<String, dynamic>> respond(ProjectOrganizerFixtureCall call) async {
    if (denied) throw const PairingFailure(PairingFailureKind.notFound);
    final all = switch (call.kind) {
      ProjectOrganizerKind.goal => [row(call.kind, goalId)],
      ProjectOrganizerKind.task => [
        row(call.kind, taskId),
        row(call.kind, secondTaskId),
      ],
      ProjectOrganizerKind.subtask => [row(call.kind, stepId)],
    };
    final rows = all
        .where(
          (item) =>
              (call.parentId == null ||
                  (call.kind == ProjectOrganizerKind.task
                          ? item['goal_id']
                          : item['task_id']) ==
                      call.parentId) &&
              (call.assignee == null ||
                  item['assignee'] == call.assignee!.name) &&
              (call.status == null || item['state'] == call.status!.name) &&
              (call.cursor == null ||
                  (item['id'] as String).compareTo(call.cursor!) > 0),
        )
        .toList();
    if (call.id != null) {
      final found = rows.where((item) => item['id'] == call.id);
      if (found.isEmpty) {
        throw const PairingFailure(PairingFailureKind.notFound);
      }
      return found.single;
    }
    final more = rows.length > call.limit,
        visible = rows.take(call.limit).toList();
    return page(
      call,
      visible,
      next: more ? visible.last['id'] as String : null,
    );
  }

  void expire() {
    current = false;
    invalidations.add(null);
  }

  Future<void> close() async {
    await repository.dispose();
    await invalidations.close();
  }
}
