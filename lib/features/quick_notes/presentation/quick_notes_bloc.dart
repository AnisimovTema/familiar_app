import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/quick_notes.dart';
import '../domain/notes_sync.dart';

sealed class QuickNotesEvent {
  const QuickNotesEvent(this.scope);
  final QuickNoteScope scope;
}

class QuickNotesOpened extends QuickNotesEvent {
  const QuickNotesOpened(super.scope);
}

class QuickNotesSearched extends QuickNotesEvent {
  const QuickNotesSearched(super.scope, this.query);
  final String query;
}

class QuickNotesMore extends QuickNotesEvent {
  const QuickNotesMore(super.scope);
}

class QuickNotesArchiveFilter extends QuickNotesEvent {
  const QuickNotesArchiveFilter(super.scope, this.archived);
  final bool archived;
}

class QuickNotesScopeInvalidated extends QuickNotesEvent {
  const QuickNotesScopeInvalidated(super.scope);
}

class QuickNoteSaved extends QuickNotesEvent {
  const QuickNoteSaved(
    super.scope, {
    required this.request,
    required this.draft,
    this.id,
    this.expectedRevision,
  });
  final Object request;
  final QuickNoteDraft draft;
  final String? id;
  final int? expectedRevision;
}

class QuickNoteArchived extends QuickNotesEvent {
  const QuickNoteArchived(
    super.scope, {
    required this.request,
    required this.id,
    required this.expectedRevision,
    this.restore = false,
  });
  final Object request;
  final String id;
  final int expectedRevision;
  final bool restore;
}

class QuickNoteRecover extends QuickNotesEvent {
  const QuickNoteRecover(super.scope);
}

class QuickNoteRetryOriginal extends QuickNotesEvent {
  const QuickNoteRetryOriginal(super.scope);
}

enum QuickNoteOperation { save, archive, restore }

enum NotesPendingStatus { submitting, unconfirmed }

class NotesPending {
  const NotesPending(this.command, this.request, this.stamp, this.status);
  final NotesMutation command;
  final Object request, stamp;
  final NotesPendingStatus status;
  NotesPending withStatus(NotesPendingStatus next) =>
      NotesPending(command, request, stamp, next);
}

class QuickNoteResult {
  const QuickNoteResult({
    required this.request,
    required this.scope,
    required this.operation,
    this.receipt,
    this.failure,
  });
  final Object request;
  final QuickNoteScope scope;
  final QuickNoteOperation operation;
  final NotesReceipt? receipt;
  final QuickNoteFailureKind? failure;
  String? get noteId => receipt?.note.id;
  bool get succeeded => receipt != null && failure == null;
  bool get unconfirmed => failure == QuickNoteFailureKind.unconfirmed;
}

class QuickNotesState {
  QuickNotesState({
    Map<QuickNoteScope, QuickNotesPage> pages = const {},
    Map<QuickNoteScope, NotesPending> pending = const {},
    Map<QuickNoteScope, QuickNoteFailureKind> errors = const {},
    Set<QuickNoteScope> loading = const {},
    this.result,
  }) : pages = Map.unmodifiable(pages),
       pending = Map.unmodifiable(pending),
       errors = Map.unmodifiable(errors),
       loading = Set.unmodifiable(loading);
  final Map<QuickNoteScope, QuickNotesPage> pages;
  final Map<QuickNoteScope, NotesPending> pending;
  final Map<QuickNoteScope, QuickNoteFailureKind> errors;
  final Set<QuickNoteScope> loading;
  final QuickNoteResult? result;
  QuickNotesPage? page(QuickNoteScope scope) => pages[scope];
}

typedef _Query = ({String query, int limit, bool archived});

class QuickNotesBloc extends Bloc<QuickNotesEvent, QuickNotesState> {
  QuickNotesBloc(this._repository, {String Function()? operationId})
    : _operationId = operationId ?? newNotesOperationId,
      super(QuickNotesState()) {
    _invalidations = _repository.invalidatedScopes.listen((scope) {
      if (!isClosed) add(QuickNotesScopeInvalidated(scope));
    });
    on<QuickNotesOpened>(
      (e, emit) => _load(e.scope, emit, _requested(e.scope)),
    );
    on<QuickNotesSearched>((e, emit) async {
      if (e.query.length <= 120) {
        await _load(e.scope, emit, (
          query: e.query,
          limit: pageSize,
          archived: _requested(e.scope).archived,
        ));
      }
    });
    on<QuickNotesMore>((e, emit) async {
      final page = state.page(e.scope);
      if (page != null && page.hasMore && page.limit < 1000) {
        await _load(e.scope, emit, (
          query: page.query,
          limit: (page.limit + pageSize).clamp(1, 1000),
          archived: page.archived,
        ));
      }
    });
    on<QuickNotesArchiveFilter>(
      (e, emit) => _load(e.scope, emit, (
        query: _requested(e.scope).query,
        limit: pageSize,
        archived: e.archived,
      )),
    );
    on<QuickNotesScopeInvalidated>((e, emit) => _clear(e.scope, emit));
    on<QuickNoteSaved>(
      (e, emit) => _start(
        NotesMutation(
          operationId: _operationId(),
          scope: e.scope,
          kind: e.id == null
              ? NotesMutationKind.create
              : NotesMutationKind.update,
          noteId: e.id,
          expectedRevision: e.expectedRevision,
          draft: e.draft,
        ),
        e.request,
        emit,
      ),
    );
    on<QuickNoteArchived>(
      (e, emit) => _start(
        NotesMutation(
          operationId: _operationId(),
          scope: e.scope,
          kind: e.restore
              ? NotesMutationKind.restore
              : NotesMutationKind.archive,
          noteId: e.id,
          expectedRevision: e.expectedRevision,
        ),
        e.request,
        emit,
      ),
    );
    on<QuickNoteRetryOriginal>((e, emit) async {
      final pending = state.pending[e.scope];
      if (pending == null || pending.status != NotesPendingStatus.unconfirmed) {
        return;
      }
      if (!_repository.canWrite(e.scope) ||
          _repository.scopeStamp(e.scope) != pending.stamp) {
        _clear(e.scope, emit);
        return;
      }
      await _run(pending.withStatus(NotesPendingStatus.submitting), emit);
    });
    on<QuickNoteRecover>((e, emit) async {
      final pending = state.pending[e.scope];
      if (pending == null || pending.status != NotesPendingStatus.unconfirmed) {
        return;
      }
      if (!_repository.canWrite(e.scope) ||
          _repository.scopeStamp(e.scope) != pending.stamp) {
        _clear(e.scope, emit);
        return;
      }
      await _run(
        pending.withStatus(NotesPendingStatus.submitting),
        emit,
        recover: true,
      );
    });
  }

  static const pageSize = 20;
  final AsyncQuickNotesRepository _repository;
  final String Function() _operationId;
  late final StreamSubscription<QuickNoteScope> _invalidations;
  final _query = <QuickNoteScope, _Query>{};
  final _loads = <QuickNoteScope, int>{};
  final _stamps = <QuickNoteScope, Object>{};
  bool get isDemo => _repository.isDemo;
  bool canWrite(QuickNoteScope scope) => _repository.canWrite(scope);
  bool requestedArchive(QuickNoteScope scope) => _requested(scope).archived;
  String requestedQuery(QuickNoteScope scope) => _requested(scope).query;
  _Query _requested(QuickNoteScope scope) =>
      _query[scope] ?? (query: '', limit: pageSize, archived: false);

  QuickNoteOperation _operation(NotesMutation command) =>
      switch (command.kind) {
        NotesMutationKind.create ||
        NotesMutationKind.update => QuickNoteOperation.save,
        NotesMutationKind.archive => QuickNoteOperation.archive,
        NotesMutationKind.restore => QuickNoteOperation.restore,
      };

  void _clear(QuickNoteScope scope, Emitter<QuickNotesState> emit) {
    _loads[scope] = (_loads[scope] ?? 0) + 1;
    _query.remove(scope);
    _stamps.remove(scope);
    emit(
      QuickNotesState(
        pages: {...state.pages}..remove(scope),
        pending: {...state.pending}..remove(scope),
        errors: {...state.errors, scope: QuickNoteFailureKind.revoked},
        loading: {...state.loading}..remove(scope),
        result: state.result?.scope == scope ? null : state.result,
      ),
    );
  }

  Object? _currentStamp(QuickNoteScope scope, Emitter<QuickNotesState> emit) {
    final stamp = _repository.scopeStamp(scope);
    if (stamp == null ||
        (_stamps.containsKey(scope) && _stamps[scope] != stamp)) {
      _clear(scope, emit);
      return null;
    }
    _stamps[scope] = stamp;
    return stamp;
  }

  bool _stillCurrent(
    QuickNoteScope scope,
    Object stamp,
    Emitter<QuickNotesState> emit,
  ) {
    if (emit.isDone || isClosed) return false;
    if (_stamps[scope] != stamp) return false;
    if (_repository.scopeStamp(scope) != stamp) {
      _clear(scope, emit);
      return false;
    }
    return true;
  }

  Future<void> _load(
    QuickNoteScope scope,
    Emitter<QuickNotesState> emit,
    _Query query,
  ) async {
    final stamp = _currentStamp(scope, emit);
    if (stamp == null) return;
    final sequence = (_loads[scope] ?? 0) + 1;
    _loads[scope] = sequence;
    _query[scope] = query;
    final prior = state.page(scope);
    // Never render the previous archive filter or search as the new result.
    final retain =
        prior != null &&
        prior.archived == query.archived &&
        prior.query == query.query;
    emit(
      QuickNotesState(
        pages: retain ? state.pages : ({...state.pages}..remove(scope)),
        pending: state.pending,
        loading: {...state.loading, scope},
        errors: {...state.errors}..remove(scope),
        result: state.result,
      ),
    );
    try {
      final page = await _repository.list(
        scope,
        query: query.query,
        limit: query.limit,
        archived: query.archived,
      );
      if (!_stillCurrent(scope, stamp, emit) || _loads[scope] != sequence) {
        return;
      }
      if (page.scope != scope ||
          page.query != query.query ||
          page.archived != query.archived ||
          page.limit != query.limit ||
          page.items.length > page.limit ||
          (page.total != null && page.total! < page.items.length) ||
          (page.total == null && page.serverHasMore == null) ||
          page.items.any(
            (note) =>
                note.scope != scope ||
                note.archived != query.archived ||
                note.id.isEmpty ||
                note.revision < 1 ||
                note.updatedAt.isBefore(note.createdAt),
          ) ||
          page.items.map((note) => note.id).toSet().length !=
              page.items.length) {
        throw const QuickNoteFailure(QuickNoteFailureKind.invalidReceipt);
      }
      emit(
        QuickNotesState(
          pages: {...state.pages, scope: page},
          pending: state.pending,
          loading: {...state.loading}..remove(scope),
          errors: {...state.errors}..remove(scope),
          result: state.result,
        ),
      );
    } on QuickNoteFailure catch (failure) {
      if (!_stillCurrent(scope, stamp, emit) || _loads[scope] != sequence) {
        return;
      }
      if (failure.kind == QuickNoteFailureKind.revoked ||
          failure.kind == QuickNoteFailureKind.invalidScope) {
        _clear(scope, emit);
        return;
      }
      emit(
        QuickNotesState(
          pages: {...state.pages}..remove(scope),
          pending: state.pending,
          loading: {...state.loading}..remove(scope),
          errors: {...state.errors, scope: failure.kind},
          result: state.result,
        ),
      );
    } catch (_) {
      if (_stillCurrent(scope, stamp, emit) && _loads[scope] == sequence) {
        emit(
          QuickNotesState(
            pages: {...state.pages}..remove(scope),
            pending: state.pending,
            loading: {...state.loading}..remove(scope),
            errors: {...state.errors, scope: QuickNoteFailureKind.unavailable},
            result: state.result,
          ),
        );
      }
    }
  }

  Future<void> _start(
    NotesMutation command,
    Object request,
    Emitter<QuickNotesState> emit,
  ) async {
    final scope = command.scope;
    // One unresolved mutation per scope, no new command while awaiting a
    // receipt. UI gates controls as well; this also defends direct events.
    if (state.pending.containsKey(scope)) return;
    final stamp = _repository.scopeStamp(scope);
    if (stamp == null) {
      _clear(scope, emit);
      return;
    }
    try {
      command.validate();
      if (!_repository.canWrite(scope) || _currentStamp(scope, emit) == null) {
        throw const QuickNoteFailure(QuickNoteFailureKind.invalidScope);
      }
    } on QuickNoteFailure catch (failure) {
      _finish(command, request, emit, failure: failure.kind);
      return;
    }
    await _run(
      NotesPending(command, request, stamp, NotesPendingStatus.submitting),
      emit,
    );
  }

  Future<void> _run(
    NotesPending pending,
    Emitter<QuickNotesState> emit, {
    bool recover = false,
  }) async {
    final command = pending.command, scope = command.scope;
    emit(
      QuickNotesState(
        pages: state.pages,
        pending: {...state.pending, scope: pending},
        loading: state.loading,
        errors: state.errors,
        result: state.result,
      ),
    );
    try {
      final receipt = await (recover
          ? _repository.recover(command)
          : _repository.submit(command));
      if (!_stillCurrent(scope, pending.stamp, emit) ||
          !identical(state.pending[scope], pending)) {
        return;
      }
      receipt.validateFor(command);
      _finish(command, pending.request, emit, receipt: receipt);
      await _load(scope, emit, _requested(scope));
    } on QuickNoteFailure catch (failure) {
      if (!_stillCurrent(scope, pending.stamp, emit) ||
          !identical(state.pending[scope], pending)) {
        return;
      }
      if (failure.kind == QuickNoteFailureKind.revoked ||
          failure.kind == QuickNoteFailureKind.invalidScope) {
        _clear(scope, emit);
        return;
      }
      // A malformed receipt or transport uncertainty must never be treated as
      // failure-before-write: only explicit recovery of this command can confirm.
      final uncertain =
          recover ||
          failure.kind == QuickNoteFailureKind.unconfirmed ||
          failure.kind == QuickNoteFailureKind.invalidReceipt;
      if (uncertain) {
        _markUnconfirmed(pending, emit);
      } else {
        _finish(command, pending.request, emit, failure: failure.kind);
      }
    } catch (_) {
      // Unexpected adapter errors also leave mutation outcome unknown.
      // No raw exception or note content is surfaced.
      if (_stillCurrent(scope, pending.stamp, emit) &&
          identical(state.pending[scope], pending)) {
        _markUnconfirmed(pending, emit);
      }
    }
  }

  void _markUnconfirmed(NotesPending pending, Emitter<QuickNotesState> emit) {
    final command = pending.command;
    emit(
      QuickNotesState(
        pages: state.pages,
        pending: {
          ...state.pending,
          command.scope: pending.withStatus(NotesPendingStatus.unconfirmed),
        },
        loading: state.loading,
        errors: state.errors,
        result: QuickNoteResult(
          request: pending.request,
          scope: command.scope,
          operation: _operation(command),
          failure: QuickNoteFailureKind.unconfirmed,
        ),
      ),
    );
  }

  void _finish(
    NotesMutation command,
    Object request,
    Emitter<QuickNotesState> emit, {
    NotesReceipt? receipt,
    QuickNoteFailureKind? failure,
  }) {
    emit(
      QuickNotesState(
        pages: state.pages,
        pending: {...state.pending}..remove(command.scope),
        loading: state.loading,
        errors: state.errors,
        result: QuickNoteResult(
          request: request,
          scope: command.scope,
          operation: _operation(command),
          receipt: receipt,
          failure: failure,
        ),
      ),
    );
  }

  @override
  Future<void> close() async {
    await _invalidations.cancel();
    _stamps.clear();
    return super.close();
  }
}
