import '../domain/quick_notes.dart';

/// Session-local, bounded synthetic notes. No file/database/network access.
class DemoQuickNotesRepository implements QuickNotesRepository {
  DemoQuickNotesRepository({
    required Iterable<String> projectIds,
    required bool russian,
    DateTime Function()? clock,
    bool seed = true,
  }) : _scopes = {
         const QuickNoteScope.personal(),
         ...projectIds.map(QuickNoteScope.project),
       },
       _clock = clock ?? DateTime.now {
    if (seed) {
      for (final scope in _scopes) {
        final count = scope.isPersonal ? 24 : 3;
        for (var i = 0; i < count; i++) {
          final date = DateTime.utc(2026, 1, 1).add(Duration(days: i));
          final id = 'fixture-note-${_nextId++}';
          final label = scope.isPersonal
              ? (russian ? 'Личный пример' : 'Personal sample')
              : (russian ? 'Пример проекта' : 'Project sample');
          _notes[id] = QuickNote(
            id: id,
            scope: scope,
            draft: QuickNoteDraft(
              title: '$label ${i + 1}',
              body: russian
                  ? 'Условный текст для демонстрации списка заметок.'
                  : 'Synthetic text for the quick notes list.',
            ),
            createdAt: date,
            updatedAt: date,
            revision: 1,
          );
        }
      }
    }
  }

  final Set<QuickNoteScope> _scopes;
  final DateTime Function() _clock;
  final _notes = <String, QuickNote>{};
  var _nextId = 1;

  @override
  bool supports(QuickNoteScope scope) => _scopes.contains(scope);

  void _requireScope(QuickNoteScope scope) {
    if (!supports(scope)) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidScope);
    }
  }

  QuickNote _requireNote(
    QuickNoteScope scope,
    String id,
    int expectedRevision,
  ) {
    _requireScope(scope);
    final note = _notes[id];
    // Foreign and missing IDs are indistinguishable; never return a foreign note.
    if (note == null || note.scope != scope) {
      throw const QuickNoteFailure(QuickNoteFailureKind.notFound);
    }
    if (note.revision != expectedRevision) {
      throw const QuickNoteFailure(QuickNoteFailureKind.conflict);
    }
    return note;
  }

  @override
  QuickNotesPage list(
    QuickNoteScope scope, {
    required String query,
    required int limit,
    bool archived = false,
  }) {
    _requireScope(scope);
    if (limit < 1 || limit > 1000 || query.length > 120) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidDraft);
    }
    final needle = query.trim().toLowerCase();
    final list =
        _notes.values
            .where(
              (note) =>
                  note.scope == scope &&
                  note.archived == archived &&
                  (needle.isEmpty ||
                      note.title.toLowerCase().contains(needle) ||
                      note.draft.body.toLowerCase().contains(needle)),
            )
            .toList()
          ..sort((a, b) {
            final updated = b.updatedAt.compareTo(a.updatedAt);
            return updated == 0 ? b.id.compareTo(a.id) : updated;
          });
    return QuickNotesPage(
      scope: scope,
      query: query,
      limit: limit,
      total: list.length,
      archived: archived,
      items: list.take(limit).toList(),
    );
  }

  @override
  QuickNote create(QuickNoteScope scope, QuickNoteDraft draft) {
    _requireScope(scope);
    draft.validate();
    if (_notes.values.where((note) => note.scope == scope).length >= 1000) {
      throw const QuickNoteFailure(QuickNoteFailureKind.unavailable);
    }
    final id = 'local-note-${_nextId++}', now = _clock().toUtc();
    return _notes[id] = QuickNote(
      id: id,
      scope: scope,
      draft: draft,
      createdAt: now,
      updatedAt: now,
      revision: 1,
    );
  }

  @override
  QuickNote update(
    QuickNoteScope scope,
    String id,
    int expectedRevision,
    QuickNoteDraft draft,
  ) {
    final prior = _requireNote(scope, id, expectedRevision);
    if (prior.archived) {
      throw const QuickNoteFailure(QuickNoteFailureKind.conflict);
    }
    draft.validate();
    if (prior.draft.title == draft.title &&
        prior.draft.body == draft.body &&
        prior.draft.format == draft.format) {
      return prior;
    }
    final now = _clock().toUtc();
    return _notes[id] = QuickNote(
      id: id,
      scope: scope,
      draft: draft,
      createdAt: prior.createdAt,
      updatedAt: now.isBefore(prior.updatedAt) ? prior.updatedAt : now,
      revision: prior.revision + 1,
    );
  }

  @override
  QuickNote archive(QuickNoteScope scope, String id, int expectedRevision) =>
      _changeArchive(scope, id, expectedRevision, true);

  @override
  QuickNote restore(QuickNoteScope scope, String id, int expectedRevision) =>
      _changeArchive(scope, id, expectedRevision, false);

  QuickNote _changeArchive(
    QuickNoteScope scope,
    String id,
    int revision,
    bool archived,
  ) {
    final prior = _requireNote(scope, id, revision);
    if (prior.archived == archived) return prior;
    final now = _clock().toUtc();
    return _notes[id] = QuickNote(
      id: id,
      scope: scope,
      draft: prior.draft,
      createdAt: prior.createdAt,
      updatedAt: now.isBefore(prior.updatedAt) ? prior.updatedAt : now,
      revision: prior.revision + 1,
      archived: archived,
    );
  }
}
