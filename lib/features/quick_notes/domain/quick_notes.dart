/// Explicit scope distinct from task notes, project files and global memory.
class QuickNoteScope {
  const QuickNoteScope.personal() : projectId = null;
  const QuickNoteScope.project(String this.projectId);
  final String? projectId;
  bool get isPersonal => projectId == null;
  String get key => projectId == null ? 'personal' : 'project:$projectId';
  @override
  bool operator ==(Object other) =>
      other is QuickNoteScope && other.projectId == projectId;
  @override
  int get hashCode => projectId.hashCode;
}

enum QuickNoteFormat { plain, markdown }

enum QuickNoteFailureKind {
  invalidScope,
  notFound,
  invalidDraft,
  conflict,
  unavailable,
}

class QuickNoteFailure implements Exception {
  const QuickNoteFailure(this.kind);
  final QuickNoteFailureKind kind;
  @override
  String toString() => 'QuickNoteFailure(${kind.name})';
}

class QuickNoteDraft {
  const QuickNoteDraft({
    this.title = '',
    required this.body,
    this.format = QuickNoteFormat.plain,
  });
  final String title, body;
  final QuickNoteFormat format;
  void validate() {
    if ((title.trim().isEmpty && body.trim().isEmpty) ||
        title.length > 120 ||
        body.length > 16000) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidDraft);
    }
  }

  /// Title inference is display-only, preserving the original body/format.
  String get displayTitle {
    final explicit = title.trim();
    if (explicit.isNotEmpty) return explicit;
    final first = body
        .split('\n')
        .map((line) => line.trim())
        .firstWhere((line) => line.isNotEmpty, orElse: () => '');
    final cleaned = format == QuickNoteFormat.markdown
        ? first.replaceFirst(RegExp(r'^#{1,6}\s+'), '')
        : first;
    return cleaned.runes.length > 80
        ? '${String.fromCharCodes(cleaned.runes.take(80))}…'
        : cleaned;
  }
}

class QuickNote {
  const QuickNote({
    required this.id,
    required this.scope,
    required this.draft,
    required this.createdAt,
    required this.updatedAt,
    required this.revision,
  });
  final String id;
  final QuickNoteScope scope;
  final QuickNoteDraft draft;
  final DateTime createdAt, updatedAt;
  final int revision;
  String get title => draft.displayTitle;
}

class QuickNotesPage {
  QuickNotesPage({
    required this.scope,
    required this.query,
    required this.limit,
    required this.total,
    required List<QuickNote> items,
  }) : items = List.unmodifiable(items);
  final QuickNoteScope scope;
  final String query;
  final int limit, total;
  final List<QuickNote> items;
  bool get hasMore => items.length < total;
}

abstract interface class QuickNotesRepository {
  bool supports(QuickNoteScope scope);
  QuickNotesPage list(
    QuickNoteScope scope, {
    required String query,
    required int limit,
  });
  QuickNote create(QuickNoteScope scope, QuickNoteDraft draft);
  QuickNote update(
    QuickNoteScope scope,
    String id,
    int expectedRevision,
    QuickNoteDraft draft,
  );
  void delete(QuickNoteScope scope, String id, int expectedRevision);
}
