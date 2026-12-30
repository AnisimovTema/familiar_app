import '../domain/quick_notes.dart';
import '../domain/notes_sync.dart';

/// Explicitly demo-only adapter with in-session idempotent operation receipts.
/// The live adapter is separate and unavailable until a scoped Core contract.
class DemoAsyncNotesRepository implements AsyncQuickNotesRepository {
  DemoAsyncNotesRepository(this.demo);
  final QuickNotesRepository demo;
  final _stamp = Object();
  final _receipts = <String, (NotesMutation, NotesReceipt)>{};
  @override
  bool get isDemo => true;
  @override
  Object? scopeStamp(QuickNoteScope scope) =>
      demo.supports(scope) ? _stamp : null;
  @override
  Stream<QuickNoteScope> get invalidatedScopes => const Stream.empty();
  @override
  bool canWrite(QuickNoteScope scope) => demo.supports(scope);
  @override
  Future<QuickNotesPage> list(
    QuickNoteScope scope, {
    required String query,
    required int limit,
    required bool archived,
  }) async => demo.list(scope, query: query, limit: limit, archived: archived);
  @override
  Future<NotesReceipt> submit(NotesMutation command) async {
    command.validate();
    final known = _receipts[command.operationId];
    if (known != null) {
      if (!known.$1.matches(command)) {
        throw const QuickNoteFailure(QuickNoteFailureKind.conflict);
      }
      return known.$2;
    }
    // A bounded in-session ledger, never evict a known receipt to create
    // ambiguity during recovery.
    if (_receipts.length >= 10000) {
      throw const QuickNoteFailure(QuickNoteFailureKind.unavailable);
    }
    final note = switch (command.kind) {
      NotesMutationKind.create => demo.create(command.scope, command.draft!),
      NotesMutationKind.update => demo.update(
        command.scope,
        command.noteId!,
        command.expectedRevision!,
        command.draft!,
      ),
      NotesMutationKind.archive => demo.archive(
        command.scope,
        command.noteId!,
        command.expectedRevision!,
      ),
      NotesMutationKind.restore => demo.restore(
        command.scope,
        command.noteId!,
        command.expectedRevision!,
      ),
    };
    final receipt = NotesReceipt(
      operationId: command.operationId,
      kind: command.kind,
      note: note,
    );
    receipt.validateFor(command);
    _receipts[command.operationId] = (command, receipt);
    return receipt;
  }

  @override
  Future<NotesReceipt> recover(NotesMutation command) async {
    final known = _receipts[command.operationId];
    if (known == null) {
      throw const QuickNoteFailure(QuickNoteFailureKind.unconfirmed);
    }
    if (!known.$1.matches(command)) {
      throw const QuickNoteFailure(QuickNoteFailureKind.conflict);
    }
    return known.$2;
  }
}
