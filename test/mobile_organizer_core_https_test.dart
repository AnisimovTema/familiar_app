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

final python = Platform.environment['FAMILIAR_ORGANIZER_TLS_PYTHON'];
final script = Platform.environment['FAMILIAR_ORGANIZER_TLS_HARNESS'];
final harnessSha =
    Platform.environment['FAMILIAR_ORGANIZER_TLS_HARNESS_SHA256'];
final enabled = python != null && script != null && harnessSha != null;
const skipReason =
    'Set FAMILIAR_ORGANIZER_TLS_PYTHON, FAMILIAR_ORGANIZER_TLS_HARNESS and FAMILIAR_ORGANIZER_TLS_HARNESS_SHA256 for isolated Core organizer fixture.';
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
  final repo = client.openOrganizerReadFixture(fixture.organizerGrant);
  addTearDown(repo.dispose);
  return (fixture, client, repo);
}

const personal = OrganizerReadScope.personal();

void main() {
  test(
    'actual Core organizer HTTPS read, exact child progress and keysets, independent grant revoke',
    () async {
      final (fixture, client, repo) = await _paired();
      final goalId = fixture.fixtureId('goal_id'),
          emptyGoalId = fixture.fixtureId('empty_goal_id'),
          dueId = fixture.fixtureId('due_task_id'),
          projectId = fixture.fixtureId('denied_project_id');
      final first = await repo.load(
        personal,
        OrganizerReadKind.goal,
        cursor: null,
        limit: 1,
      );
      expect(first.hasMore, true);
      final second = await repo.load(
        personal,
        OrganizerReadKind.goal,
        cursor: first.nextCursor,
        limit: 1,
      );
      expect(second.items.single.id, lessThan(first.items.single.id));
      expect(
        {first.items.single.id, second.items.single.id},
        {goalId, emptyGoalId},
      );
      final goal = await repo.detail(personal, (
        kind: OrganizerReadKind.goal,
        id: goalId,
      ));
      expect(goal.criterion, 'Fixture criterion');
      expect(goal.progress.percent, 33.33);
      expect(goal.progress.done, 1);
      expect(goal.progress.included, 3);
      expect(goal.progress.cancelled, 1);
      final emptyGoal = await repo.detail(personal, (
        kind: OrganizerReadKind.goal,
        id: emptyGoalId,
      ));
      expect(emptyGoal.progress.total, 0);
      expect(emptyGoal.progress.percent, 0);
      final due = await repo.detail(personal, (
        kind: OrganizerReadKind.task,
        id: dueId,
      ));
      expect(due.note, 'Fixture personal task note');
      expect(due.nextStep, 'Fixture next step');
      expect(due.dueDate, DateTime.utc(2026, 12, 31));
      expect(due.goalId, goalId);
      expect(due.progress.percent, 50);
      expect(due.progress.included, 2);
      expect(due.progress.cancelled, 1);

      final childPage = await repo.children(
        personal,
        goal.key,
        cursor: null,
        limit: 2,
      );
      expect(childPage.parentRevision, goal.revision);
      expect(childPage.progress, goal.progress);
      expect(childPage.hasMore, true);
      final childTail = await repo.children(
        personal,
        goal.key,
        cursor: childPage.nextCursor,
        limit: 2,
      );
      final childIds = [
        ...childPage.items,
        ...childTail.items,
      ].map((c) => c.id).toList();
      expect(childIds.toSet(), {
        dueId,
        fixture.fixtureId('doing_task_id'),
        fixture.fixtureId('done_task_id'),
        fixture.fixtureId('cancelled_task_id'),
      });
      expect(
        childIds,
        orderedEquals(childIds.toList()..sort((a, b) => b.compareTo(a))),
      );

      final stepPage = await repo.children(
        personal,
        due.key,
        cursor: null,
        limit: 1,
      );
      final stepTail = await repo.children(
        personal,
        due.key,
        cursor: stepPage.nextCursor,
        limit: 2,
      );
      final steps = [...stepPage.items, ...stepTail.items];
      expect(steps.map((s) => s.id), orderedEquals(fixture.subtaskIds));
      expect(stepPage.progress, due.progress);
      expect(
        (await repo.subtaskDetail(personal, dueId, steps.first.id)).status,
        OrganizerReadStatus.done,
      );
      await expectLater(
        repo.subtaskDetail(
          personal,
          fixture.fixtureId('doing_task_id'),
          steps.first.id,
        ),
        throwsA(failure(OrganizerReadFailureKind.notFound)),
      );
      await expectLater(
        repo.load(
          OrganizerReadScope.project('$projectId'),
          OrganizerReadKind.task,
          cursor: null,
          limit: 20,
        ),
        throwsA(failure(OrganizerReadFailureKind.invalidScope)),
      );

      final bloc = OrganizerReadBloc(repo, personal);
      addTearDown(bloc.close);
      await bloc.refresh();
      expect(bloc.state.collection(OrganizerReadKind.goal).items, hasLength(2));
      expect(
        bloc.state.collection(OrganizerReadKind.task).items.map((i) => i.id),
        contains(fixture.fixtureId('ungrouped_task_id')),
      );
      await bloc.loadDetail(due.key);
      expect(bloc.state.details[due.key]!.children, hasLength(3));
      expect(bloc.state.details[due.key]!.item!.nextStep, 'Fixture next step');
      await fixture.command('revoke_organizer');
      await bloc.refresh();
      expect(bloc.state.revoked, true);
      expect(bloc.state.collections, isEmpty);
      expect(bloc.state.details, isEmpty);
      expect(repo.scopeStamp(personal), isNull);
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
    'actual Core device revoke invalidates organizer and paired session',
    () async {
      final (fixture, client, repo) = await _paired();
      expect(
        (await repo.load(
          personal,
          OrganizerReadKind.task,
          cursor: null,
          limit: 1,
        )).items,
        hasLength(1),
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
