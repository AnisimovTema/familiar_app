import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/mobile_pairing_fixture_client.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/quick_notes/data/mobile_notes_fixture_repository.dart';
import 'package:familiar/features/quick_notes/domain/notes_sync.dart';
import 'package:familiar/features/quick_notes/domain/quick_notes.dart';
import 'package:familiar/features/quick_notes/presentation/quick_notes_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pairing_crypto_fixture.dart';

final python = Platform.environment['FAMILIAR_NOTES_TLS_PYTHON'];
final script = Platform.environment['FAMILIAR_NOTES_TLS_HARNESS'];
final harnessSha = Platform.environment['FAMILIAR_NOTES_TLS_HARNESS_SHA256'];
final enabled = python != null && script != null && harnessSha != null;
const skipReason =
    'Set FAMILIAR_NOTES_TLS_PYTHON, FAMILIAR_NOTES_TLS_HARNESS and FAMILIAR_NOTES_TLS_HARNESS_SHA256 for isolated Core notes fixture.';
Matcher failure(QuickNoteFailureKind kind) =>
    isA<QuickNoteFailure>().having((e) => e.kind, 'kind', kind);

/// Private pipe test driver; stdout bootstrap is never emitted to test output,
/// persisted or included in assertion error text. Python owns fixture lifetime,
/// ephemeral TLS leaf/CA and synthetic database disposal.
class _Harness {
  _Harness(
    this._process,
    this._lines,
    this._stderr,
    this.signer,
    this._bootstrap,
  );
  final Process _process;
  final StreamIterator<String> _lines;
  final Future<String> _stderr;
  final FixtureP256Signer signer;
  Map<String, dynamic> _bootstrap;
  bool _closed = false;

  static Future<_Harness> start({
    bool textMock = true,
    String certificate = 'valid',
  }) async {
    final source = await File(script!).readAsBytes();
    if (sha256.convert(source).toString() != harnessSha!.toLowerCase()) {
      throw StateError('Isolated fixture source hash mismatch');
    }
    final signer = FixtureP256Signer();
    final process = await Process.start(python!, [
      '-B',
      script!,
      '--fixture-stdio',
    ]);
    final lines = StreamIterator(
      process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    final stderr = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .join()
        .then((text) {
          if (text.contains('fixture requires private stdin/stdout pipes')) {
            return 'pipe policy';
          }
          if (text.contains('TLS fixture failed')) {
            return 'fixture internal failure';
          }
          if (text.contains('ModuleNotFoundError')) {
            return 'fixture dependency unavailable';
          }
          if (text.contains('PermissionError')) {
            return 'fixture permission failure';
          }
          return text.isEmpty ? 'no diagnostic' : 'sanitized child diagnostic';
        });
    try {
      process.stdin.writeln(
        jsonEncode({
          'public_key_spki_der': pairingBase64Url(
            await signer.publicKeySpkiDer(),
          ),
          'text_mock': textMock,
          'certificate_fixture': certificate,
        }),
      );
      await process.stdin.flush();
      final data = await _read(lines);
      if (data['type'] != 'bootstrap' ||
          data['server_identity'] != '127.0.0.1' ||
          data['actor_id'] != 'owner-local') {
        throw StateError('Invalid synthetic fixture bootstrap');
      }
      return _Harness(process, lines, stderr, signer, data);
    } catch (_) {
      await process.stdin.close();
      int code;
      try {
        code = await process.exitCode.timeout(const Duration(seconds: 15));
      } on TimeoutException {
        process.kill();
        await process.exitCode;
        code = -1;
      }
      await lines.cancel();
      final diagnostic = await stderr;
      throw StateError(
        'Synthetic fixture startup failed (exit $code; $diagnostic)',
      );
    }
  }

  static Future<Map<String, dynamic>> _read(
    StreamIterator<String> lines,
  ) async {
    if (!await lines.moveNext().timeout(const Duration(seconds: 20))) {
      throw StateError('Fixture pipe closed');
    }
    try {
      final line = lines.current;
      if (line.length > 16384) throw StateError('Fixture output limit');
      final data = jsonDecode(line);
      if (data is! Map<String, dynamic>) {
        throw StateError('Invalid fixture record');
      }
      return data;
    } catch (_) {
      throw StateError('Invalid fixture output');
    }
  }

  T _field<T>(String name) {
    final value = _bootstrap[name];
    if (value is! T) throw StateError('Invalid fixture bootstrap field');
    return value;
  }

  Uri get origin => Uri.parse(_field<String>('base_url'));
  Uint8List get caPem =>
      Uint8List.fromList(utf8.encode(_field<String>('ca_pem')));
  List<int> get readIds => _field<List>('read_chat_ids').cast<int>();
  List<int> get converseIds => _field<List>('converse_chat_ids').cast<int>();
  int get foreignId => _field<int>('foreign_chat_id');

  PairingEnrollment enrollment({List<int>? trustOverride}) => PairingEnrollment(
    approvedOrigin: origin,
    approvedCaSha256: sha256.convert(trustOverride ?? caPem).toString(),
    deviceId: _field<String>('device_id'),
    generation: _field<int>('generation'),
    expiresAtUnix: _field<int>('expires_at'),
    bearer: _field<String>('challenge'),
    signingPayload: decodePairingBase64Url(_field<String>('signing_payload')),
    keyFingerprint: signer.fingerprint,
    readChatIds: readIds,
    converseChatIds: converseIds,
    coreBindingDigest: _field<String>('core_binding_digest'),
  );

  List<NotesFixtureGrant> get notesGrants {
    final raw = _field<List>('notes_scopes');
    if (raw.length != 3) throw StateError('Unexpected fixture scope count');
    return raw.map((entry) {
      if (entry is! Map<String, dynamic> ||
          entry.length != 3 ||
          entry['read'] != true ||
          entry['write'] is! bool ||
          (entry['project_id'] != null && entry['project_id'] is! int)) {
        throw StateError('Invalid fixture notes scope');
      }
      final id = entry['project_id'];
      return NotesFixtureGrant(
        scope: id == null
            ? const QuickNoteScope.personal()
            : QuickNoteScope.project('$id'),
        write: entry['write'] as bool,
      );
    }).toList();
  }

  QuickNoteScope get foreignNotes =>
      QuickNoteScope.project('${_field<int>('foreign_notes_project_id')}');
  Future<void> command(String command) async {
    _process.stdin.writeln(jsonEncode({'command': command}));
    await _process.stdin.flush();
    final response = await _read(_lines);
    if (response['type'] != 'ack' ||
        response['command'] != command ||
        (command == 'revoke' && response['revoked'] != true)) {
      throw StateError('Fixture control failed');
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    var stopped = false;
    try {
      _process.stdin.writeln(jsonEncode({'command': 'stop'}));
      await _process.stdin.flush();
      final response = await _read(_lines);
      stopped =
          response['type'] == 'stopped' &&
          response['reason'] == 'stop' &&
          response['disposed'] == true;
    } catch (_) {
      /* Checked exit/cleanup below. */
    } finally {
      _bootstrap = {};
      try {
        await _process.stdin.close();
      } catch (_) {}
      int code;
      try {
        code = await _process.exitCode.timeout(const Duration(seconds: 15));
      } on TimeoutException {
        _process.kill();
        await _process.exitCode;
        code = -1;
      }
      await _lines.cancel();
      await _stderr;
      if (code != 0 || !stopped) {
        throw StateError('Synthetic fixture did not dispose cleanly');
      }
    }
  }
}

Future<(_Harness, MobilePairingFixtureClient)> _paired() async {
  final fixture = await _Harness.start(textMock: false);
  addTearDown(fixture.close);
  final client = MobilePairingFixtureClient.trustedLoopback(
    origin: fixture.origin,
    trustedCaPem: fixture.caPem,
    approvedCaSha256: sha256.convert(fixture.caPem).toString(),
    bearerStore: FixtureBearerVault(),
    requestTimeout: const Duration(seconds: 8),
  );
  addTearDown(client.dispose);
  await client.exchange(fixture.enrollment(), signer: fixture.signer);
  return (fixture, client);
}

MobileNotesFixtureRepository _connect(
  _Harness fixture,
  MobilePairingFixtureClient client, {
  List<NotesFixtureGrant>? grants,
}) {
  final repo = client.openNotesFixture(grants ?? fixture.notesGrants);
  addTearDown(repo.dispose);
  return repo;
}

const personal = QuickNoteScope.personal();
NotesMutation create(
  QuickNoteScope scope,
  String body, {
  String title = 'Same title',
}) => NotesMutation(
  operationId: newNotesOperationId(),
  scope: scope,
  kind: NotesMutationKind.create,
  draft: QuickNoteDraft(title: title, body: body),
);
NotesMutation change(
  QuickNote note,
  NotesMutationKind kind, {
  QuickNoteDraft? draft,
}) => NotesMutation(
  operationId: newNotesOperationId(),
  scope: note.scope,
  kind: kind,
  noteId: note.id,
  expectedRevision: note.revision,
  draft: draft,
);

/// Drop the first *actual* server receipt after its committed response and
/// simulate delivery loss at the repository boundary. Never resend automatically.
class _LoseFirstReceipt implements AsyncQuickNotesRepository {
  _LoseFirstReceipt(this.delegate);
  final MobileNotesFixtureRepository delegate;
  final submissions = <NotesMutation>[], recoveries = <NotesMutation>[];
  @override
  bool get isDemo => false;
  @override
  Object? scopeStamp(QuickNoteScope scope) => delegate.scopeStamp(scope);
  @override
  bool canWrite(QuickNoteScope scope) => delegate.canWrite(scope);
  @override
  Stream<QuickNoteScope> get invalidatedScopes => delegate.invalidatedScopes;
  @override
  Future<QuickNotesPage> list(
    QuickNoteScope scope, {
    required String query,
    required int limit,
    required bool archived,
  }) => delegate.list(scope, query: query, limit: limit, archived: archived);
  @override
  Future<NotesReceipt> submit(NotesMutation command) async {
    submissions.add(command);
    final receipt = await delegate.submit(command);
    if (submissions.length == 1) {
      throw const QuickNoteFailure(QuickNoteFailureKind.unconfirmed);
    }
    return receipt;
  }

  @override
  Future<NotesReceipt> recover(NotesMutation command) {
    recoveries.add(command);
    return delegate.recover(command);
  }
}

void main() {
  test(
    'actual Core notes HTTPS canonical scopes, immutable receipt, CAS archive restore, revoke',
    () async {
      final (fixture, client) = await _paired();
      final repo = _connect(fixture, client);
      final other = _connect(fixture, client);
      final writeProject = fixture.notesGrants
          .singleWhere((g) => !g.scope.isPersonal && g.write)
          .scope;
      final readProject = fixture.notesGrants
          .singleWhere((g) => !g.write)
          .scope;
      final command = create(personal, 'Literal text\n# Markdown as text\nЖ');
      final created = (await repo.submit(command)).note;
      expect(created.scope, personal);
      expect(created.draft.body, command.draft!.body);
      expect(created.revision, 1);
      expect(
        (await other.list(
          personal,
          query: 'Same title',
          limit: 20,
          archived: false,
        )).items.single.id,
        created.id,
      );
      final projectNote = (await repo.submit(
        create(writeProject, 'Project only'),
      )).note;
      expect(
        (await other.list(
          writeProject,
          query: 'Same title',
          limit: 20,
          archived: false,
        )).items.single.id,
        projectNote.id,
      );
      await expectLater(
        repo.loadDetail(writeProject, created.id),
        throwsA(failure(QuickNoteFailureKind.notFound)),
      );
      final readOnlyPage = await repo.list(
        readProject,
        query: 'Same title',
        limit: 20,
        archived: false,
      );
      expect(readOnlyPage.items.single.draft.body, 'Read-only fixture note');
      expect(repo.canWrite(readProject), false);
      await expectLater(
        repo.submit(create(readProject, 'Forbidden')),
        throwsA(failure(QuickNoteFailureKind.invalidScope)),
      );
      // Deliberately forged *local fixture metadata* is still denied by Core.
      final unknown = _connect(
        fixture,
        client,
        grants: [NotesFixtureGrant(scope: fixture.foreignNotes, write: true)],
      );
      await expectLater(
        unknown.list(
          fixture.foreignNotes,
          query: '',
          limit: 20,
          archived: false,
        ),
        throwsA(failure(QuickNoteFailureKind.revoked)),
      );
      expect(unknown.scopeStamp(fixture.foreignNotes), isNull);

      final update = change(
        created,
        NotesMutationKind.update,
        draft: const QuickNoteDraft(title: 'Same title', body: 'Changed'),
      );
      final updated = (await other.submit(update)).note;
      expect(updated.revision, 2);
      final noOp = change(
        updated,
        NotesMutationKind.update,
        draft: updated.draft,
      );
      final unchanged = await repo.submit(noOp);
      expect(unchanged.note.revision, updated.revision);
      expect((await repo.recover(noOp)).note.revision, updated.revision);
      expect((await repo.recover(command)).note.revision, 1);
      expect((await repo.submit(command)).note.draft.body, command.draft!.body);
      await expectLater(
        repo.submit(
          change(
            created,
            NotesMutationKind.update,
            draft: const QuickNoteDraft(body: 'stale'),
          ),
        ),
        throwsA(failure(QuickNoteFailureKind.conflict)),
      );
      final archive = change(updated, NotesMutationKind.archive);
      final archived = (await repo.submit(archive)).note;
      expect(archived.archived, true);
      final alreadyArchived = await repo.submit(
        change(archived, NotesMutationKind.archive),
      );
      expect(alreadyArchived.note.revision, archived.revision);
      expect(
        (await other.list(
          personal,
          query: '',
          limit: 20,
          archived: false,
        )).items,
        isEmpty,
      );
      expect(
        (await other.list(
          personal,
          query: '',
          limit: 20,
          archived: true,
        )).items.single.id,
        created.id,
      );
      await expectLater(
        repo.loadDetail(personal, created.id),
        throwsA(failure(QuickNoteFailureKind.notFound)),
      );
      expect(
        (await other.loadDetail(
          personal,
          created.id,
          includeArchived: true,
        )).archived,
        true,
      );
      final restored = (await other.submit(
        change(archived, NotesMutationKind.restore),
      )).note;
      expect(restored.revision, 4);
      expect(restored.archived, false);
      expect((await repo.recover(archive)).note.archived, true);
      final history = await repo.loadHistory(personal, created.id, limit: 2);
      expect(history.items.length, 2);
      expect(history.hasMore, true);
      final tail = await repo.loadHistory(
        personal,
        created.id,
        limit: 2,
        offset: 2,
      );
      expect(
        {
          ...history.items.map((r) => r.revision),
          ...tail.items.map((r) => r.revision),
        },
        {1, 2, 3, 4},
      );

      await fixture.command('revoke_notes_personal');
      await expectLater(
        repo.list(personal, query: '', limit: 20, archived: false),
        throwsA(failure(QuickNoteFailureKind.revoked)),
      );
      expect(repo.scopeStamp(personal), isNull);
      expect(
        (await repo.list(
          writeProject,
          query: '',
          limit: 20,
          archived: false,
        )).items.single.id,
        projectNote.id,
      );
      await fixture.command('revoke');
      await expectLater(
        repo.list(writeProject, query: '', limit: 20, archived: false),
        throwsA(failure(QuickNoteFailureKind.revoked)),
      );
      expect(repo.scopeStamp(writeProject), isNull);
      expect(client.activeSession, isNull);
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );

  test(
    'actual Core write response lost at client, explicit receipt recovery and replay cannot duplicate note',
    () async {
      final (fixture, client) = await _paired();
      final repo = _connect(fixture, client), read = _connect(fixture, client);
      final loss = _LoseFirstReceipt(repo);
      final bloc = QuickNotesBloc(loss);
      addTearDown(bloc.close);
      final request = Object();
      final pendingResult = bloc.stream.firstWhere(
        (s) => s.result?.unconfirmed == true,
      );
      bloc.add(
        QuickNoteSaved(
          personal,
          request: request,
          draft: const QuickNoteDraft(
            title: 'Fixture recovery',
            body: 'Exact body\n',
          ),
        ),
      );
      await pendingResult.timeout(const Duration(seconds: 15));
      expect(
        bloc.state.pending[personal]!.status,
        NotesPendingStatus.unconfirmed,
      );
      expect(bloc.state.result!.succeeded, false);
      final committed = await read.list(
        personal,
        query: 'Fixture recovery',
        limit: 20,
        archived: false,
      );
      expect(committed.items, hasLength(1));
      expect(committed.items.single.draft.body, 'Exact body\n');
      bloc.add(
        QuickNoteSaved(
          personal,
          request: Object(),
          draft: const QuickNoteDraft(body: 'Should not send'),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(loss.submissions, hasLength(1));
      final confirmed = bloc.stream.firstWhere(
        (s) => s.result?.succeeded == true,
      );
      bloc.add(const QuickNoteRecover(personal));
      final state = await confirmed.timeout(const Duration(seconds: 15));
      expect(state.result!.request, same(request));
      expect(loss.recoveries.single, same(loss.submissions.single));
      expect(state.result!.receipt!.note.id, committed.items.single.id);
      final repeated = await repo.submit(loss.submissions.single);
      expect(repeated.note.id, committed.items.single.id);
      expect(
        (await read.list(
          personal,
          query: 'Fixture recovery',
          limit: 20,
          archived: false,
        )).items,
        hasLength(1),
      );
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
