import 'dart:async';

import 'package:familiar/features/home/data/demo_home_feed_repository.dart';
import 'package:familiar/features/home/domain/home_feed.dart';
import 'package:familiar/features/home/presentation/home_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

final _anchor = DateTime(2026, 12, 30, 12);

FeedItem _item(
  String id,
  int day, {
  int hour = 10,
  FeedStatus status = FeedStatus.information,
}) => FeedItem(
  id: id,
  occurredAt: DateTime(2026, 12, 30 + day, hour),
  source: FeedSource.assistant,
  status: status,
  title: id,
  description: 'fixture only',
);

class _Call {
  const _Call(this.group, this.cursor, this.limit, this.anchor);
  final FeedGroup group;
  final String? cursor;
  final int limit;
  final DateTime anchor;
}

class _Repository implements HomeFeedRepository {
  _Repository([this.handler]);
  final Future<FeedPage> Function(_Call)? handler;
  final calls = <_Call>[];
  final _demo = DemoHomeFeedRepository();

  @override
  Future<FeedPage> loadPage({
    required FeedGroup group,
    required DateTime anchor,
    required int limit,
    String? cursor,
  }) async {
    final call = _Call(group, cursor, limit, anchor);
    calls.add(call);
    final custom = handler;
    if (custom != null) return custom(call);
    return _demo.loadPage(
      group: group,
      anchor: anchor,
      limit: limit,
      cursor: cursor,
    );
  }
}

Future<HomeState> _event(
  HomeBloc bloc,
  HomeEvent event,
  bool Function(HomeState) matches,
) async {
  final next = bloc.stream.firstWhere(matches);
  bloc.add(event);
  return next;
}

Future<HomeState> _start(HomeBloc bloc) => _event(
  bloc,
  const HomeStarted(),
  (state) =>
      state.groups[FeedGroup.attention]!.loaded &&
      state.groups[FeedGroup.today]!.loaded,
);

FeedPage _page(
  FeedGroup group, [
  List<FeedItem> items = const [],
  String? cursor,
]) => FeedPage(group: group, items: items, nextCursor: cursor);

void main() {
  test(
    'local calendar classification at year boundary; attention overrides age',
    () {
      final now = DateTime(2027, 1, 1, 0, 5);
      FeedItem dated(String id, DateTime date, FeedStatus status) => FeedItem(
        id: id,
        occurredAt: date,
        source: FeedSource.assistant,
        status: status,
        title: id,
        description: 'synthetic',
      );
      expect(
        classifyFeedItem(
          dated('today', DateTime(2027, 1, 1, 0), FeedStatus.information),
          now,
        ),
        FeedGroup.today,
      );
      expect(
        classifyFeedItem(
          dated(
            'yesterday',
            DateTime(2026, 12, 31, 23, 55),
            FeedStatus.completed,
          ),
          now,
        ),
        FeedGroup.yesterday,
      );
      expect(
        classifyFeedItem(
          dated('two days ago', DateTime(2026, 12, 30), FeedStatus.information),
          now,
        ),
        FeedGroup.recent,
      );
      expect(
        classifyFeedItem(
          dated(
            'old attention',
            DateTime(2026, 1, 1),
            FeedStatus.needsAttention,
          ),
          now,
        ),
        FeedGroup.attention,
      );
      expect(
        classifyFeedItem(
          dated('future', DateTime(2027, 1, 2), FeedStatus.planned),
          now,
        ),
        isNull,
      );
      expect(FeedGroup.values, [
        FeedGroup.attention,
        FeedGroup.today,
        FeedGroup.yesterday,
        FeedGroup.recent,
      ]);
    },
  );

  test(
    'initial load only opens attention and today; attention cannot be collapsed',
    () async {
      final repository = _Repository();
      final bloc = HomeBloc(repository, now: () => _anchor);
      addTearDown(bloc.close);
      final state = await _start(bloc);
      expect(repository.calls.map((call) => call.group).toSet(), {
        FeedGroup.attention,
        FeedGroup.today,
      });
      expect(repository.calls.every((call) => call.limit == 20), isTrue);
      expect(state.groups[FeedGroup.attention]!.expanded, isTrue);
      expect(state.groups[FeedGroup.yesterday]!.loaded, isFalse);
      expect(state.groups[FeedGroup.recent]!.loaded, isFalse);
      bloc.add(const HomeGroupToggled(FeedGroup.attention));
      bloc.add(const HomeMoreRequested(FeedGroup.recent));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.groups[FeedGroup.attention]!.expanded, isTrue);
      expect(repository.calls, hasLength(2));
    },
  );

  test(
    'expand recent loads 20, show more loads rest; collapse retains data',
    () async {
      final repository = _Repository();
      final bloc = HomeBloc(repository, now: () => _anchor);
      addTearDown(bloc.close);
      await _start(bloc);
      final first = await _event(
        bloc,
        const HomeGroupToggled(FeedGroup.recent),
        (state) => state.groups[FeedGroup.recent]!.loaded,
      );
      expect(first.groups[FeedGroup.recent]!.items, hasLength(20));
      expect(first.groups[FeedGroup.recent]!.nextCursor, '20');
      final second = await _event(
        bloc,
        const HomeMoreRequested(FeedGroup.recent),
        (state) => state.groups[FeedGroup.recent]!.items.length == 26,
      );
      final items = second.groups[FeedGroup.recent]!.items;
      expect(items.map((item) => item.id).toSet(), hasLength(26));
      expect(
        items,
        orderedEquals(<FeedItem>[...items]..sort(compareFeedItems)),
      );
      expect(second.groups[FeedGroup.recent]!.nextCursor, isNull);
      final calls = repository.calls.length;
      await _event(
        bloc,
        const HomeGroupToggled(FeedGroup.recent),
        (state) => !state.groups[FeedGroup.recent]!.expanded,
      );
      await _event(
        bloc,
        const HomeGroupToggled(FeedGroup.recent),
        (state) => state.groups[FeedGroup.recent]!.expanded,
      );
      bloc.add(const HomeMoreRequested(FeedGroup.recent));
      await Future<void>.delayed(Duration.zero);
      expect(repository.calls, hasLength(calls));
      expect(bloc.state.groups[FeedGroup.recent]!.items, orderedEquals(items));
    },
  );

  test(
    'overlapping unordered pages deduplicate stable ids and sort ties deterministically',
    () async {
      final a = _item('a', -2);
      final b = _item('b', -4);
      final c = _item('c', -2);
      final repository = _Repository((call) async {
        if (call.group != FeedGroup.recent) return _page(call.group);
        return call.cursor == null
            ? _page(call.group, [b, a, a], 'page2')
            : _page(call.group, [a, c]);
      });
      final bloc = HomeBloc(repository, now: () => _anchor);
      addTearDown(bloc.close);
      await _start(bloc);
      await _event(
        bloc,
        const HomeGroupToggled(FeedGroup.recent),
        (state) => state.groups[FeedGroup.recent]!.loaded,
      );
      final result = await _event(
        bloc,
        const HomeMoreRequested(FeedGroup.recent),
        (state) => state.groups[FeedGroup.recent]!.items.length == 3,
      );
      expect(result.groups[FeedGroup.recent]!.items.map((item) => item.id), [
        'a',
        'c',
        'b',
      ]);
    },
  );

  test('mandatory attention wins duplicate cross-group race', () async {
    final attention = Completer<FeedPage>();
    final repository = _Repository((call) async {
      if (call.group == FeedGroup.attention) return attention.future;
      return _page(call.group, [_item('same', 0)]);
    });
    final bloc = HomeBloc(repository, now: () => _anchor);
    addTearDown(bloc.close);
    final todayReady = bloc.stream.firstWhere(
      (state) => state.groups[FeedGroup.today]!.loaded,
    );
    bloc.add(const HomeStarted());
    expect((await todayReady).groups[FeedGroup.today]!.items.single.id, 'same');
    final ready = bloc.stream.firstWhere(
      (state) => state.groups[FeedGroup.attention]!.loaded,
    );
    attention.complete(
      _page(FeedGroup.attention, [
        _item('same', -5, status: FeedStatus.needsAttention),
      ]),
    );
    final state = await ready;
    expect(state.groups[FeedGroup.attention]!.items.single.id, 'same');
    expect(state.groups[FeedGroup.today]!.items, isEmpty);
  });

  test('wrong-group page fails closed; explicit retry succeeds', () async {
    var wrong = true;
    final repository = _Repository((call) async {
      if (call.group == FeedGroup.recent) {
        return wrong
            ? _page(call.group, [_item('wrong', 0)])
            : _page(call.group, [_item('valid', -4)]);
      }
      return _page(call.group);
    });
    final bloc = HomeBloc(repository, now: () => _anchor);
    addTearDown(bloc.close);
    await _start(bloc);
    final failed = await _event(
      bloc,
      const HomeGroupToggled(FeedGroup.recent),
      (state) => state.groups[FeedGroup.recent]!.error,
    );
    expect(failed.groups[FeedGroup.recent]!.items, isEmpty);
    wrong = false;
    final result = await _event(
      bloc,
      const HomeGroupRetryRequested(FeedGroup.recent),
      (state) => state.groups[FeedGroup.recent]!.loaded,
    );
    expect(result.groups[FeedGroup.recent]!.items.single.id, 'valid');
    expect(result.groups[FeedGroup.recent]!.error, isFalse);
  });

  test(
    'repeated cursor rejects page rather than looping; no partial mutation',
    () async {
      var repeated = true;
      final repository = _Repository((call) async {
        if (call.group != FeedGroup.recent) return _page(call.group);
        if (call.cursor == null) {
          return _page(call.group, [_item('first', -2)], 'cursor1');
        }
        return _page(call.group, [
          _item('next', -3),
        ], repeated ? 'cursor1' : null);
      });
      final bloc = HomeBloc(repository, now: () => _anchor);
      addTearDown(bloc.close);
      await _start(bloc);
      await _event(
        bloc,
        const HomeGroupToggled(FeedGroup.recent),
        (state) => state.groups[FeedGroup.recent]!.loaded,
      );
      final error = await _event(
        bloc,
        const HomeMoreRequested(FeedGroup.recent),
        (state) => state.groups[FeedGroup.recent]!.error,
      );
      expect(error.groups[FeedGroup.recent]!.items.map((item) => item.id), [
        'first',
      ]);
      repeated = false;
      final result = await _event(
        bloc,
        const HomeGroupRetryRequested(FeedGroup.recent),
        (state) => state.groups[FeedGroup.recent]!.items.length == 2,
      );
      expect(result.groups[FeedGroup.recent]!.nextCursor, isNull);
    },
  );

  test(
    'refresh ignores an in-flight older response and updates anchor',
    () async {
      final old = Completer<FeedPage>();
      var now = _anchor;
      var attentionCalls = 0;
      final repository = _Repository((call) async {
        if (call.group == FeedGroup.attention) {
          attentionCalls++;
          if (attentionCalls == 1) return old.future;
          return _page(call.group, [
            _item('new', 0, status: FeedStatus.needsAttention),
          ]);
        }
        return _page(call.group);
      });
      final bloc = HomeBloc(repository, now: () => now);
      addTearDown(bloc.close);
      final todayReady = bloc.stream.firstWhere(
        (state) => state.groups[FeedGroup.today]!.loaded,
      );
      bloc.add(const HomeStarted());
      await todayReady;
      now = now.add(const Duration(days: 1));
      final fresh = await _event(
        bloc,
        const HomeRefreshRequested(),
        (state) => state.groups[FeedGroup.attention]!.items.any(
          (item) => item.id == 'new',
        ),
      );
      expect(fresh.anchor, now);
      old.complete(
        _page(FeedGroup.attention, [
          _item('old', -2, status: FeedStatus.needsAttention),
        ]),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        bloc.state.groups[FeedGroup.attention]!.items.map((item) => item.id),
        ['new'],
      );
    },
  );

  test(
    'quick widget hide/add/move are idempotent and do not touch mandatory feed',
    () async {
      final bloc = HomeBloc(_Repository(), now: () => _anchor);
      addTearDown(bloc.close);
      await _start(bloc);
      await _event(
        bloc,
        const QuickWidgetVisibilityChanged(
          QuickWidgetKind.timer,
          visible: false,
        ),
        (state) => !state.widgets.contains(QuickWidgetKind.timer),
      );
      expect(bloc.state.hiddenWidgets, [QuickWidgetKind.timer]);
      await _event(
        bloc,
        const QuickWidgetVisibilityChanged(
          QuickWidgetKind.timer,
          visible: true,
        ),
        (state) => state.widgets.last == QuickWidgetKind.timer,
      );
      await _event(
        bloc,
        const QuickWidgetMoved(QuickWidgetKind.timer, QuickMove.up),
        (state) => state.widgets[2] == QuickWidgetKind.timer,
      );
      final before = bloc.state.widgets;
      bloc.add(
        const QuickWidgetVisibilityChanged(
          QuickWidgetKind.timer,
          visible: true,
        ),
      );
      bloc.add(const QuickWidgetMoved(QuickWidgetKind.stopwatch, QuickMove.up));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.widgets, orderedEquals(before));
      expect(bloc.state.widgets.toSet(), hasLength(4));
      expect(bloc.state.groups[FeedGroup.attention]!.expanded, isTrue);
    },
  );
}
