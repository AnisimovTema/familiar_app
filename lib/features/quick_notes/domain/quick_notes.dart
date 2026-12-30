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
  unconfirmed,
  revoked,
  invalidReceipt,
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
    this.archived = false,
  });
  final String id;
  final QuickNoteScope scope;
  final QuickNoteDraft draft;
  final DateTime createdAt, updatedAt;
  final int revision;
  final bool archived;
  String get title => draft.displayTitle;
}

class QuickNotesPage {
  QuickNotesPage({
    required this.scope,
    required this.query,
    required this.limit,
    this.total,
    this.serverHasMore,
    required List<QuickNote> items,
    this.archived = false,
  }) : items = List.unmodifiable(items);
  final QuickNoteScope scope;
  final String query;
  final int limit;
  final int? total;
  final bool? serverHasMore;
  final bool archived;
  final List<QuickNote> items;
  bool get hasMore => serverHasMore ?? (total != null && items.length < total!);
}

abstract interface class QuickNotesRepository {
  bool supports(QuickNoteScope scope);
  QuickNotesPage list(
    QuickNoteScope scope, {
    required String query,
    required int limit,
    bool archived = false,
  });
  QuickNote create(QuickNoteScope scope, QuickNoteDraft draft);
  QuickNote update(
    QuickNoteScope scope,
    String id,
    int expectedRevision,
    QuickNoteDraft draft,
  );
  QuickNote archive(QuickNoteScope scope, String id, int expectedRevision);
  QuickNote restore(QuickNoteScope scope, String id, int expectedRevision);
}
