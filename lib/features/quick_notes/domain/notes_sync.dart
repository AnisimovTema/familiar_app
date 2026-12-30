import 'dart:math';

import 'quick_notes.dart';

enum NotesMutationKind { create, update, archive, restore }

/// App-side operation identity, generated once and retained for explicit
/// recovery. This is not a wire schema or an owner authorization proof.
String newNotesOperationId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256),
  ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
}

class NotesMutation {
  const NotesMutation({
    required this.operationId,
    required this.scope,
    required this.kind,
    this.noteId,
    this.expectedRevision,
    this.draft,
  });
  final String operationId;
  final QuickNoteScope scope;
  final NotesMutationKind kind;
  final String? noteId;
  final int? expectedRevision;
  final QuickNoteDraft? draft;
  void validate() {
    final create = kind == NotesMutationKind.create;
    final editing = create || kind == NotesMutationKind.update;
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(operationId) ||
        (scope.projectId != null && scope.projectId!.isEmpty) ||
        (create && (noteId != null || expectedRevision != null)) ||
        (!create &&
            (noteId == null ||
                noteId!.isEmpty ||
                expectedRevision == null ||
                expectedRevision! < 1)) ||
        (editing != (draft != null))) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidDraft);
    }
    draft?.validate();
  }

  bool matches(NotesMutation other) =>
      operationId == other.operationId &&
      scope == other.scope &&
      kind == other.kind &&
      noteId == other.noteId &&
      expectedRevision == other.expectedRevision &&
      sameDraft(draft, other.draft);
}

bool sameDraft(QuickNoteDraft? a, QuickNoteDraft? b) =>
    a?.title == b?.title && a?.body == b?.body && a?.format == b?.format;

/// A confirmed result only; adapters must not create one from an HTTP status,
/// optimistic UI, or inferred history. No receipt means no confirmed success.
class NotesReceipt {
  const NotesReceipt({
    required this.operationId,
    required this.kind,
    required this.note,
  });
  final String operationId;
  final NotesMutationKind kind;
  final QuickNote note;

  void validateFor(NotesMutation command) {
    final expected = command.expectedRevision;
    if (operationId != command.operationId ||
        kind != command.kind ||
        note.scope != command.scope ||
        note.id.isEmpty ||
        (command.noteId != null && note.id != command.noteId) ||
        (expected == null
            ? note.revision != 1
            : (note.revision != expected && note.revision != expected + 1)) ||
        note.updatedAt.isBefore(note.createdAt) ||
        note.archived != (kind == NotesMutationKind.archive) ||
        (command.draft != null && !sameDraft(command.draft, note.draft))) {
      throw const QuickNoteFailure(QuickNoteFailureKind.invalidReceipt);
    }
  }
}

/// Explicit async client seam. The adapter supplies a current opaque access
/// stamp for each granted scope (not a bearer or PIN). Changes invalidate all
/// cached content and pending operations for that scope.
abstract interface class AsyncQuickNotesRepository {
  bool get isDemo;
  Object? scopeStamp(QuickNoteScope scope);
  bool canWrite(QuickNoteScope scope);
  Stream<QuickNoteScope> get invalidatedScopes;
  Future<QuickNotesPage> list(
    QuickNoteScope scope, {
    required String query,
    required int limit,
    required bool archived,
  });
  Future<NotesReceipt> submit(NotesMutation command);

  /// Explicitly recover the original operation, never synthesize success or
  /// generate a new identity. Adapter decides how to query/replay per contract.
  Future<NotesReceipt> recover(NotesMutation command);
}

class UnavailableAsyncNotesRepository implements AsyncQuickNotesRepository {
  const UnavailableAsyncNotesRepository();
  @override
  bool get isDemo => false;
  @override
  Object? scopeStamp(QuickNoteScope scope) => null;
  @override
  bool canWrite(QuickNoteScope scope) => false;
  @override
  Stream<QuickNoteScope> get invalidatedScopes => const Stream.empty();
  @override
  Future<QuickNotesPage> list(
    QuickNoteScope scope, {
    required String query,
    required int limit,
    required bool archived,
  }) async => throw const QuickNoteFailure(QuickNoteFailureKind.unavailable);
  @override
  Future<NotesReceipt> submit(NotesMutation command) async =>
      throw const QuickNoteFailure(QuickNoteFailureKind.unavailable);
  @override
  Future<NotesReceipt> recover(NotesMutation command) async =>
      throw const QuickNoteFailure(QuickNoteFailureKind.unavailable);
}
