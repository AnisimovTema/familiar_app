import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/quick_notes.dart';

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

class QuickNoteDeleted extends QuickNotesEvent {
  const QuickNoteDeleted(
    super.scope, {
    required this.request,
    required this.id,
    required this.expectedRevision,
  });
  final Object request;
  final String id;
  final int expectedRevision;
}

enum QuickNoteOperation { save, delete }

class QuickNoteResult {
  const QuickNoteResult({
    required this.request,
    required this.scope,
    required this.operation,
    this.noteId,
    this.failure,
  });
  final Object request;
  final QuickNoteScope scope;
  final QuickNoteOperation operation;
  final String? noteId;
  final QuickNoteFailureKind? failure;
  bool get succeeded => failure == null;
}

class QuickNotesState {
  QuickNotesState({
    Map<QuickNoteScope, QuickNotesPage> pages = const {},
    this.result,
  }) : pages = Map.unmodifiable(pages);
  final Map<QuickNoteScope, QuickNotesPage> pages;
  final QuickNoteResult? result;
  QuickNotesPage? page(QuickNoteScope scope) => pages[scope];
}

class QuickNotesBloc extends Bloc<QuickNotesEvent, QuickNotesState> {
  QuickNotesBloc(this._repository) : super(QuickNotesState()) {
    on<QuickNotesOpened>((e, emit) {
      if (_repository.supports(e.scope) && state.page(e.scope) == null) {
        _load(e.scope, emit, query: '', limit: pageSize);
      }
    });
    on<QuickNotesSearched>((e, emit) {
      if (_repository.supports(e.scope) && e.query.length <= 120) {
        _load(e.scope, emit, query: e.query, limit: pageSize);
      }
    });
    on<QuickNotesMore>((e, emit) {
      final page = state.page(e.scope);
      if (page != null && page.hasMore) {
        _load(
          e.scope,
          emit,
          query: page.query,
          limit: (page.limit + pageSize).clamp(1, 1000),
        );
      }
    });
    on<QuickNoteSaved>((e, emit) {
      try {
        if ((e.id == null) != (e.expectedRevision == null)) {
          throw const QuickNoteFailure(QuickNoteFailureKind.invalidDraft);
        }
        final saved = e.id == null
            ? _repository.create(e.scope, e.draft)
            : _repository.update(e.scope, e.id!, e.expectedRevision!, e.draft);
        _refresh(
          e.scope,
          emit,
          QuickNoteResult(
            request: e.request,
            scope: e.scope,
            operation: QuickNoteOperation.save,
            noteId: saved.id,
          ),
        );
      } on QuickNoteFailure catch (failure) {
        _failure(
          e.scope,
          e.request,
          QuickNoteOperation.save,
          failure.kind,
          emit,
        );
      }
    });
    on<QuickNoteDeleted>((e, emit) {
      try {
        _repository.delete(e.scope, e.id, e.expectedRevision);
        _refresh(
          e.scope,
          emit,
          QuickNoteResult(
            request: e.request,
            scope: e.scope,
            operation: QuickNoteOperation.delete,
            noteId: e.id,
          ),
        );
      } on QuickNoteFailure catch (failure) {
        _failure(
          e.scope,
          e.request,
          QuickNoteOperation.delete,
          failure.kind,
          emit,
        );
      }
    });
  }

  static const pageSize = 20;
  final QuickNotesRepository _repository;

  void _load(
    QuickNoteScope scope,
    Emitter<QuickNotesState> emit, {
    required String query,
    required int limit,
    QuickNoteResult? result,
  }) {
    final page = _repository.list(scope, query: query, limit: limit);
    // Defensive scope/identity checks at the transport seam.
    if (page.scope != scope ||
        page.items.any((note) => note.scope != scope) ||
        page.items.map((note) => note.id).toSet().length != page.items.length) {
      return;
    }
    emit(QuickNotesState(pages: {...state.pages, scope: page}, result: result));
  }

  void _refresh(
    QuickNoteScope scope,
    Emitter<QuickNotesState> emit,
    QuickNoteResult result,
  ) {
    final page = state.page(scope);
    _load(
      scope,
      emit,
      query: page?.query ?? '',
      limit: page?.limit ?? pageSize,
      result: result,
    );
  }

  void _failure(
    QuickNoteScope scope,
    Object request,
    QuickNoteOperation operation,
    QuickNoteFailureKind failure,
    Emitter<QuickNotesState> emit,
  ) {
    emit(
      QuickNotesState(
        pages: state.pages,
        result: QuickNoteResult(
          request: request,
          scope: scope,
          operation: operation,
          failure: failure,
        ),
      ),
    );
  }
}
