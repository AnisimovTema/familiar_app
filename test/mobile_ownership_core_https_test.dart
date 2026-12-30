import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/mobile_pairing_fixture_client.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/organizer/data/mobile_organizer_fixture_repository.dart';
import 'package:familiar/features/organizer/domain/organizer_read.dart';
import 'package:familiar/features/organizer/presentation/organizer_read_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pairing_crypto_fixture.dart';

final python = Platform.environment['FAMILIAR_OWNERSHIP_TLS_PYTHON'];
final script = Platform.environment['FAMILIAR_OWNERSHIP_TLS_HARNESS'];
final harnessSha =
    Platform.environment['FAMILIAR_OWNERSHIP_TLS_HARNESS_SHA256'];
final enabled = python != null && script != null && harnessSha != null;
const skipReason =
    'Set FAMILIAR_OWNERSHIP_TLS_PYTHON, FAMILIAR_OWNERSHIP_TLS_HARNESS, FAMILIAR_OWNERSHIP_TLS_HARNESS_SHA256 for isolated Core ownership fixture.';
Matcher failure(OrganizerReadFailureKind kind) =>
    isA<OrganizerReadFailure>().having((e) => e.kind, 'kind', kind);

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

  OrganizerFixtureGrant get organizerGrant =>
      OrganizerFixtureGrant.fromFixtureMetadata(
        _field<Map<String, dynamic>>('organizer_scope'),
      );
  int fixtureId(String name) {
    final value = _field<Map<String, dynamic>>('organizer_fixture')[name];
    if (value is! int || value < 1) {
      throw StateError('Invalid synthetic fixture identifier');
    }
    return value;
  }

  List<int> get subtaskIds =>
      (_field<Map<String, dynamic>>('organizer_fixture')['subtask_ids'] as List)
          .cast<int>();
  OrganizerFixtureGrant get ownershipGrant {
    if (_field<bool>('ownership_metadata') != true) {
      throw StateError('Fixture ownership version missing');
    }
    return OrganizerFixtureGrant.fromFixtureMetadata(
      _field<Map<String, dynamic>>('organizer_scope'),
      ownershipMetadata: true,
    );
  }

  int ownershipId(String name) {
    final value = _field<Map<String, dynamic>>('ownership_fixture')[name];
    if (value is! int || value < 1) {
      throw StateError('Invalid ownership fixture identifier');
    }
    return value;
  }

  List<int> ownershipIds(String name) {
    final value = _field<Map<String, dynamic>>('ownership_fixture')[name];
    if (value is! List || value.any((id) => id is! int || id < 1)) {
      throw StateError('Invalid ownership fixture identifiers');
    }
    return value.cast<int>();
  }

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

Future<(_Harness, MobilePairingFixtureClient, MobileOrganizerFixtureRepository)>
_paired() async {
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
  final repo = client.openOrganizerReadFixture(fixture.ownershipGrant);
  addTearDown(repo.dispose);
  return (fixture, client, repo);
}

const personal = OrganizerReadScope.personal();

void main() {
  test(
    'actual v0.12 owner-adopted and legacy unknown metadata, exact assignee paging and independent children',
    () async {
      final (fixture, client, repo) = await _paired();
      expect(repo.ownershipAvailable, true);
      final userIds = fixture.ownershipIds('user_task_ids'),
          unknownIds = fixture.ownershipIds('unknown_task_ids'),
          assistantId = fixture.ownershipId('assistant_task_id'),
          goalId = fixture.ownershipId('user_goal_id'),
          unknownGoalId = fixture.ownershipId('unknown_goal_id');
      final all = await repo.load(
        personal,
        OrganizerReadKind.task,
        cursor: null,
        limit: 20,
      );
      expect(all.items.map((i) => i.id).toSet(), {
        ...userIds,
        ...unknownIds,
        assistantId,
      });
      for (final item in all.items) {
        final ownership = item.ownership!;
        expect(ownership.validFor(personal, item.revision), true);
        if (unknownIds.contains(item.id)) {
          expect(item.owner, OrganizerReadOwner.unknown);
          expect(ownership.metadataRevision, 0);
          expect(
            ownership.provenance,
            OrganizerOwnershipProvenance.legacyUnclassified,
          );
          expect(ownership.classifiedBy, isNull);
          expect(ownership.classifiedAt, isNull);
          expect(ownership.sourceRecordRevision, isNull);
        } else {
          expect(
            item.owner,
            item.id == assistantId
                ? OrganizerReadOwner.assistant
                : OrganizerReadOwner.user,
          );
          expect(ownership.metadataRevision, 1);
          expect(
            ownership.provenance,
            OrganizerOwnershipProvenance.ownerAdopted,
          );
          expect(ownership.classifiedBy, 'owner-local');
          expect(ownership.classifiedAt!.isUtc, true);
          expect(
            ownership.sourceRecordRevision,
            lessThanOrEqualTo(item.revision),
          );
        }
      }
      final first = await repo.load(
        personal,
        OrganizerReadKind.task,
        ownerFilter: OrganizerReadOwner.user,
        cursor: null,
        limit: 1,
      );
      expect(first.hasMore, true);
      expect(first.ownerFilter, OrganizerReadOwner.user);
      final second = await repo.load(
        personal,
        OrganizerReadKind.task,
        ownerFilter: OrganizerReadOwner.user,
        cursor: first.nextCursor,
        limit: 1,
      );
      expect({first.items.single.id, second.items.single.id}, userIds.toSet());
      expect(second.hasMore, false);
      final assignments = await repo.load(
        personal,
        OrganizerReadKind.task,
        ownerFilter: OrganizerReadOwner.assistant,
        cursor: null,
        limit: 20,
      );
      expect(assignments.items.single.id, assistantId);
      final unknown = await repo.load(
        personal,
        OrganizerReadKind.task,
        ownerFilter: OrganizerReadOwner.unknown,
        cursor: null,
        limit: 20,
      );
      expect(unknown.items.map((i) => i.id).toSet(), unknownIds.toSet());
      expect(
        (await repo.load(
          personal,
          OrganizerReadKind.goal,
          ownerFilter: OrganizerReadOwner.unknown,
          cursor: null,
          limit: 20,
        )).items.single.id,
        unknownGoalId,
      );
      final goal = await repo.detail(personal, (
        kind: OrganizerReadKind.goal,
        id: goalId,
      ));
      expect(goal.owner, OrganizerReadOwner.user);
      expect(goal.criterion, 'Fixture criterion');
      expect(goal.progress.percent, 33.33);
      final children = await repo.children(
        personal,
        goal.key,
        cursor: null,
        limit: 20,
      );
      expect(children.parentOwnership, goal.ownership);
      expect(children.progress, goal.progress);
      expect(children.items.map((i) => i.owner).toSet(), {
        OrganizerReadOwner.user,
        OrganizerReadOwner.assistant,
        OrganizerReadOwner.unknown,
      });
      final assignment = await repo.detail(personal, (
        kind: OrganizerReadKind.task,
        id: assistantId,
      ));
      expect(assignment.owner, OrganizerReadOwner.assistant);
      expect(assignment.progress.percent, 50);
      expect(assignment.dueDate, DateTime.utc(2026, 12, 31));
      final steps = await repo.children(
        personal,
        assignment.key,
        cursor: null,
        limit: 20,
      );
      expect(steps.parentOwnership, assignment.ownership);
      expect(steps.items.every((i) => i.ownership == null), true);
      expect(
        (await repo.subtaskDetail(
          personal,
          assistantId,
          steps.items.first.id,
        )).ownership,
        isNull,
      );
      await expectLater(
        repo.load(
          OrganizerReadScope.project(
            '${fixture.fixtureId('denied_project_id')}',
          ),
          OrganizerReadKind.task,
          cursor: null,
          limit: 20,
        ),
        throwsA(failure(OrganizerReadFailureKind.invalidScope)),
      );

      final bloc = OrganizerReadBloc(repo, personal);
      addTearDown(bloc.close);
      await bloc.refresh();
      await bloc.setOwnerFilter(
        OrganizerReadKind.task,
        OrganizerReadOwner.assistant,
      );
      expect(
        bloc.state.collection(OrganizerReadKind.task).items.single.id,
        assistantId,
      );
      await bloc.loadDetail(assignment.key);
      expect(bloc.state.details[assignment.key]!.children, hasLength(3));
      await bloc.loadDetail(goal.key);
      expect(bloc.state.details[goal.key]!.children, hasLength(4));
      await fixture.command('revoke_organizer');
      await bloc.refresh();
      expect(bloc.state.revoked, true);
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
      expect(client.activeSession, isNotNull);
      expect(
        (await client.listChats()).map((c) => c.id).toSet(),
        fixture.readIds.toSet(),
      );
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );

  test(
    'actual v0.12 whole-device revoke drops ownership metadata and paired session',
    () async {
      final (fixture, client, repo) = await _paired();
      expect(
        (await repo.load(
          personal,
          OrganizerReadKind.task,
          ownerFilter: OrganizerReadOwner.user,
          cursor: null,
          limit: 1,
        )).items.single.ownership,
        isNotNull,
      );
      await fixture.command('revoke');
      await expectLater(
        repo.load(personal, OrganizerReadKind.goal, cursor: null, limit: 1),
        throwsA(failure(OrganizerReadFailureKind.revoked)),
      );
      expect(repo.scopeStamp(personal), isNull);
      expect(client.activeSession, isNull);
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
