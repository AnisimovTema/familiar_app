import 'dart:async';
import 'package:familiar/features/schedule/domain/schedule.dart';
import 'package:familiar/features/schedule/domain/schedule_read.dart';
import 'package:familiar/features/schedule/presentation/schedule_read_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

const scope = ScheduleReadScope.personal();
const foreign = ScheduleReadScope.project(1);

class FakeScheduleReadRepository implements ScheduleReadRepository {
  Object? stamp = Object();
  final _invalidations = StreamController<ScheduleReadScope>.broadcast(
    sync: true,
  );
  final pending = <Completer<ScheduleReadPage>>[];
  final requests =
      <
        ({
          ScheduleReadScope scope,
          ScheduleKind kind,
          String? cursor,
          int limit,
        })
      >[];
  @override
  Object? scopeStamp(ScheduleReadScope value) => value == scope ? stamp : null;
  @override
  Stream<ScheduleReadScope> get invalidatedScopes => _invalidations.stream;
  @override
  Future<ScheduleReadPage> load(
    ScheduleReadScope scope,
    ScheduleKind kind, {
    String? cursor,
    required int limit,
  }) {
    requests.add((scope: scope, kind: kind, cursor: cursor, limit: limit));
    final completer = Completer<ScheduleReadPage>();
    pending.add(completer);
    return completer.future;
  }

  void answer(int index, List<ScheduleReadItem> rows, {String? next}) {
    final r = requests[index];
    pending[index].complete(
      ScheduleReadPage(
        scope: r.scope,
        kind: r.kind,
        cursor: r.cursor,
        limit: r.limit,
        items: rows,
        nextCursor: next,
      ),
    );
  }

  void revoke(ScheduleReadScope scopeToRevoke) {
    if (scopeToRevoke == scope) stamp = null;
    _invalidations.add(scopeToRevoke);
  }

  Future<void> close() => _invalidations.close();
}

ScheduleReadItem row(
  ScheduleKind kind,
  String id, {
  ScheduleReadScope s = scope,
}) => ScheduleReadItem(scope: s, kind: kind, id: id, title: 'Synthetic $id');

void main() {
  late FakeScheduleReadRepository repo;
  late ScheduleReadBloc bloc;
  setUp(() {
    repo = FakeScheduleReadRepository();
    bloc = ScheduleReadBloc(repo, scope);
  });
  tearDown(() async {
    await bloc.close();
    await repo.close();
  });

  test(
    'separate read collections, empty is distinct from loading, paging bounded',
    () async {
      final loading = bloc.refresh();
      expect(
        bloc.state.collection(ScheduleKind.reminder).stage,
        ScheduleReadStage.loading,
      );
      repo.answer(0, [row(ScheduleKind.reminder, 'r1')], next: 'r1');
      repo.answer(1, []);
      await loading;
      expect(
        bloc.state.collection(ScheduleKind.event).stage,
        ScheduleReadStage.ready,
      );
      expect(bloc.state.collection(ScheduleKind.event).items, isEmpty);
      final more = bloc.more(ScheduleKind.reminder);
      expect(repo.requests[2].cursor, 'r1');
      expect(
        bloc.state.collection(ScheduleKind.reminder).stage,
        ScheduleReadStage.paging,
      );
      repo.answer(2, [row(ScheduleKind.reminder, 'r2')]);
      await more;
      expect(
        bloc.state.collection(ScheduleKind.reminder).items.map((i) => i.id),
        ['r1', 'r2'],
      );
    },
  );
  test(
    'wrong kind, foreign scope and duplicate cannot populate collection',
    () async {
      final loading = bloc.refresh();
      repo.answer(0, [row(ScheduleKind.event, 'wrong')]);
      repo.answer(1, [row(ScheduleKind.event, 'foreign', s: foreign)]);
      await loading;
      expect(
        bloc.state.collection(ScheduleKind.reminder).failure,
        ScheduleReadFailureKind.malformed,
      );
      expect(bloc.state.collection(ScheduleKind.event).items, isEmpty);
      final again = bloc.refresh();
      repo.answer(2, [row(ScheduleKind.reminder, 'r1')], next: 'r1');
      repo.answer(3, []);
      await again;
      final more = bloc.more(ScheduleKind.reminder);
      repo.answer(4, [row(ScheduleKind.reminder, 'r1')]);
      await more;
      expect(bloc.state.collection(ScheduleKind.reminder).items, isEmpty);
    },
  );
  test(
    'foreign revocation ignored, exact revocation empties and rejects in-flight reads',
    () async {
      final loading = bloc.refresh();
      repo.revoke(foreign);
      expect(bloc.state.revoked, isFalse);
      repo.revoke(scope);
      expect(bloc.state.revoked, isTrue);
      repo.answer(0, [row(ScheduleKind.reminder, 'stale')]);
      repo.answer(1, [row(ScheduleKind.event, 'stale')]);
      await loading;
      expect(bloc.state.collections, isEmpty);
      await bloc.refresh();
      expect(repo.requests.length, 2);
    },
  );
  test(
    'new refresh and route disposal discard stale replies and clear snapshots',
    () async {
      final first = bloc.refresh();
      final second = bloc.refresh();
      repo.answer(2, [row(ScheduleKind.reminder, 'new')]);
      repo.answer(3, []);
      await second;
      repo.answer(0, [row(ScheduleKind.reminder, 'old')]);
      repo.answer(1, []);
      await first;
      expect(
        bloc.state.collection(ScheduleKind.reminder).items.single.id,
        'new',
      );
      final third = bloc.refresh();
      bloc.clearVisible();
      repo.answer(4, [row(ScheduleKind.reminder, 'stale')]);
      repo.answer(5, []);
      await third;
      expect(bloc.state.collections, isEmpty);
    },
  );
  test('date only does not manufacture instant or reminder trigger', () {
    const event = ScheduleReadItem(
      scope: scope,
      kind: ScheduleKind.event,
      id: 'e1',
      title: 'Synthetic date-only event',
      start: ScheduleReadDate('2026-12-31'),
    );
    expect(event.start, isA<ScheduleReadDate>());
    expect(event.trigger, isNull);
    expect(event.deadline, isNull);
  });
  test('a cursor cycle clears the collection instead of looping', () async {
    final first = bloc.refresh();
    repo.answer(0, [row(ScheduleKind.reminder, 'r1')], next: 'a');
    repo.answer(1, []);
    await first;
    final second = bloc.more(ScheduleKind.reminder);
    repo.answer(2, [row(ScheduleKind.reminder, 'r2')], next: 'b');
    await second;
    final third = bloc.more(ScheduleKind.reminder);
    repo.answer(3, [row(ScheduleKind.reminder, 'r3')], next: 'a');
    await third;
    expect(
      bloc.state.collection(ScheduleKind.reminder).failure,
      ScheduleReadFailureKind.malformed,
    );
    expect(bloc.state.collection(ScheduleKind.reminder).items, isEmpty);
  });
}
