import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/home_feed.dart';

sealed class HomeEvent {
  const HomeEvent();
}

class HomeStarted extends HomeEvent {
  const HomeStarted();
}

class HomeRefreshRequested extends HomeEvent {
  const HomeRefreshRequested();
}

class HomeGroupToggled extends HomeEvent {
  const HomeGroupToggled(this.group);
  final FeedGroup group;
}

class HomeMoreRequested extends HomeEvent {
  const HomeMoreRequested(this.group);
  final FeedGroup group;
}

class HomeGroupRetryRequested extends HomeEvent {
  const HomeGroupRetryRequested(this.group);
  final FeedGroup group;
}

class QuickWidgetVisibilityChanged extends HomeEvent {
  const QuickWidgetVisibilityChanged(this.kind, {required this.visible});
  final QuickWidgetKind kind;
  final bool visible;
}

enum QuickMove { up, down }

class QuickWidgetMoved extends HomeEvent {
  const QuickWidgetMoved(this.kind, this.direction);
  final QuickWidgetKind kind;
  final QuickMove direction;
}

class FeedGroupState {
  FeedGroupState({
    required this.expanded,
    List<FeedItem> items = const [],
    this.loaded = false,
    this.loading = false,
    this.error = false,
    this.nextCursor,
    Set<String> seenCursors = const {},
  }) : items = List.unmodifiable(items),
       seenCursors = Set.unmodifiable(seenCursors);

  final bool expanded;
  final List<FeedItem> items;
  final bool loaded;
  final bool loading;
  final bool error;
  final String? nextCursor;
  final Set<String> seenCursors;

  FeedGroupState copyWith({
    bool? expanded,
    List<FeedItem>? items,
    bool? loaded,
    bool? loading,
    bool? error,
    String? nextCursor,
    bool clearCursor = false,
    Set<String>? seenCursors,
  }) => FeedGroupState(
    expanded: expanded ?? this.expanded,
    items: items ?? this.items,
    loaded: loaded ?? this.loaded,
    loading: loading ?? this.loading,
    error: error ?? this.error,
    nextCursor: clearCursor ? null : nextCursor ?? this.nextCursor,
    seenCursors: seenCursors ?? this.seenCursors,
  );
}

class HomeState {
  HomeState({
    required this.anchor,
    Map<FeedGroup, FeedGroupState>? groups,
    List<QuickWidgetKind> widgets = const [
      QuickWidgetKind.timer,
      QuickWidgetKind.stopwatch,
      QuickWidgetKind.weather,
      QuickWidgetKind.chat,
    ],
    this.started = false,
  }) : groups = Map.unmodifiable(
         groups ??
             {
               for (final group in FeedGroup.values)
                 group: FeedGroupState(
                   expanded:
                       group == FeedGroup.attention || group == FeedGroup.today,
                 ),
             },
       ),
       widgets = List.unmodifiable(widgets);

  final DateTime anchor;
  final Map<FeedGroup, FeedGroupState> groups;
  final List<QuickWidgetKind> widgets;
  final bool started;

  List<QuickWidgetKind> get hiddenWidgets => [
    for (final kind in QuickWidgetKind.values)
      if (!widgets.contains(kind)) kind,
  ];

  HomeState copyWith({
    DateTime? anchor,
    Map<FeedGroup, FeedGroupState>? groups,
    List<QuickWidgetKind>? widgets,
    bool? started,
  }) => HomeState(
    anchor: anchor ?? this.anchor,
    groups: groups ?? this.groups,
    widgets: widgets ?? this.widgets,
    started: started ?? this.started,
  );
}

class HomeBloc extends Bloc<HomeEvent, HomeState> {
  HomeBloc(this._repository, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      super(HomeState(anchor: (now ?? DateTime.now)())) {
    on<HomeEvent>(_handle);
  }

  static const pageSize = 20;
  final HomeFeedRepository _repository;
  final DateTime Function() _now;
  int _epoch = 0;

  void _updateGroup(
    FeedGroup group,
    FeedGroupState value,
    Emitter<HomeState> emit,
  ) => emit(state.copyWith(groups: {...state.groups, group: value}));

  Future<void> _handle(HomeEvent event, Emitter<HomeState> emit) async {
    if ((event is HomeStarted && !state.started) ||
        event is HomeRefreshRequested) {
      final anchor = _now();
      _epoch++;
      emit(
        state.copyWith(
          anchor: anchor,
          started: true,
          groups: {
            for (final group in FeedGroup.values)
              group: FeedGroupState(
                expanded:
                    group == FeedGroup.attention ||
                    state.groups[group]!.expanded,
              ),
          },
        ),
      );
      // Load only visible groups. Collapsed groups request their first page
      // when explicitly opened, not as background history prefetch.
      await Future.wait([
        for (final group in FeedGroup.values)
          if (state.groups[group]!.expanded) _load(group, emit),
      ]);
      return;
    }
    if (event is HomeGroupToggled) {
      final group = event.group;
      if (group == FeedGroup.attention) return;
      final current = state.groups[group]!;
      final next = !current.expanded;
      _updateGroup(group, current.copyWith(expanded: next), emit);
      if (next && !current.loaded && !current.loading) await _load(group, emit);
      return;
    }
    if (event is HomeMoreRequested) {
      final current = state.groups[event.group]!;
      if (current.expanded &&
          current.loaded &&
          !current.error &&
          current.nextCursor != null) {
        await _load(event.group, emit);
      }
      return;
    }
    if (event is HomeGroupRetryRequested) {
      final current = state.groups[event.group]!;
      if (current.expanded && current.error) await _load(event.group, emit);
      return;
    }
    if (event is QuickWidgetVisibilityChanged) {
      final next = [...state.widgets];
      if (event.visible && !next.contains(event.kind)) {
        next.add(event.kind);
      } else if (!event.visible) {
        next.remove(event.kind);
      }
      emit(state.copyWith(widgets: next));
      return;
    }
    if (event is QuickWidgetMoved) {
      final next = [...state.widgets];
      final from = next.indexOf(event.kind);
      final to = from + (event.direction == QuickMove.up ? -1 : 1);
      if (from < 0 || to < 0 || to >= next.length) return;
      next.removeAt(from);
      next.insert(to, event.kind);
      emit(state.copyWith(widgets: next));
    }
  }

  Future<void> _load(FeedGroup group, Emitter<HomeState> emit) async {
    final initial = state.groups[group]!;
    if (initial.loading || (initial.loaded && initial.nextCursor == null)) {
      return;
    }
    final epoch = _epoch;
    final cursor = initial.nextCursor;
    final anchor = state.anchor;
    _updateGroup(group, initial.copyWith(loading: true, error: false), emit);
    try {
      final page = await _repository.loadPage(
        group: group,
        anchor: anchor,
        limit: pageSize,
        cursor: cursor,
      );
      if (epoch != _epoch || emit.isDone) return;
      final current = state.groups[group]!;
      final nextCursor = page.nextCursor;
      if (page.group != group ||
          page.items.length > pageSize ||
          (nextCursor != null &&
              (nextCursor.isEmpty ||
                  nextCursor == cursor ||
                  current.seenCursors.contains(nextCursor))) ||
          page.items.any(
            (item) =>
                item.id.isEmpty || classifyFeedItem(item, anchor) != group,
          )) {
        throw StateError('Invalid scoped feed page');
      }
      final otherIds = {
        for (final entry in state.groups.entries)
          if (entry.key != group)
            for (final item in entry.value.items) item.id,
      };
      // Keep first known row identity/version on overlapping pages. If the
      // backend gives inconsistent cross-group identities, mandatory attention
      // wins regardless of which request completed first. A regular group
      // never displaces attention. Refresh reclassifies the remaining rows.
      final byId = <String, FeedItem>{
        for (final item in current.items) item.id: item,
      };
      for (final item in page.items) {
        if (group == FeedGroup.attention || !otherIds.contains(item.id)) {
          byId.putIfAbsent(item.id, () => item);
        }
      }
      final sorted = byId.values.toList()..sort(compareFeedItems);
      final updated = current.copyWith(
        items: sorted,
        loaded: true,
        loading: false,
        error: false,
        nextCursor: nextCursor,
        clearCursor: nextCursor == null,
        seenCursors: {...current.seenCursors, ?nextCursor},
      );
      if (group == FeedGroup.attention) {
        final attentionIds = byId.keys.toSet();
        emit(
          state.copyWith(
            groups: {
              for (final entry in state.groups.entries)
                entry.key: entry.key == group
                    ? updated
                    : entry.value.copyWith(
                        items: entry.value.items
                            .where((item) => !attentionIds.contains(item.id))
                            .toList(),
                      ),
            },
          ),
        );
      } else {
        _updateGroup(group, updated, emit);
      }
    } catch (_) {
      if (epoch != _epoch || emit.isDone) return;
      final current = state.groups[group]!;
      _updateGroup(group, current.copyWith(loading: false, error: true), emit);
    }
  }
}
