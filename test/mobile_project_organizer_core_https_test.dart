import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/mobile_pairing_fixture_client.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/project_organizer/data/mobile_project_organizer_fixture_repository.dart';
import 'package:familiar/features/project_organizer/domain/project_organizer_read.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pairing_crypto_fixture.dart';

final python = Platform.environment['FAMILIAR_PROJECT_ORGANIZER_TLS_PYTHON'];
final script = Platform.environment['FAMILIAR_PROJECT_ORGANIZER_TLS_HARNESS'];
final harnessSha =
    Platform.environment['FAMILIAR_PROJECT_ORGANIZER_TLS_HARNESS_SHA256'];
final enabled = python != null && script != null && harnessSha != null;
const skipReason =
    'Set FAMILIAR_PROJECT_ORGANIZER_TLS_PYTHON, FAMILIAR_PROJECT_ORGANIZER_TLS_HARNESS and FAMILIAR_PROJECT_ORGANIZER_TLS_HARNESS_SHA256 for isolated Core project organizer fixture.';
Matcher failure(ProjectOrganizerFailureKind kind) =>
    isA<ProjectOrganizerFailure>().having((e) => e.kind, 'kind', kind);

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

  static Future<_Harness> start({String certificate = 'valid'}) async {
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

  ProjectOrganizerFixtureTarget get projectTarget =>
      ProjectOrganizerFixtureTarget.fromFixtureMetadata(
        _field<Map<String, dynamic>>('project_organizer_scope'),
      );
  int projectId(String name) {
    final value = _field<Map<String, dynamic>>(
      'project_organizer_fixture',
    )[name];
    if (value is! int || value < 1) {
      throw StateError('Invalid synthetic project identity');
    }
    return value;
  }

  String recordId(String name) {
    final value = _field<Map<String, dynamic>>(
      'project_organizer_fixture',
    )[name];
    if (value is! String || !validProjectRecordId(value)) {
      throw StateError('Invalid synthetic record identity');
    }
    return value;
  }

  Future<void> command(String command) async {
    _process.stdin.writeln(jsonEncode({'command': command}));
    await _process.stdin.flush();
    final response = await _read(_lines);
    if (response['type'] != 'ack' ||
        response['command'] != command ||
        response.length != 2) {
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

Future<
  (
    _Harness,
    MobilePairingFixtureClient,
    MobileProjectOrganizerFixtureRepository,
  )
>
_paired() async {
  final fixture = await _Harness.start();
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
  final repo = client.openProjectOrganizerReadFixture(fixture.projectTarget);
  addTearDown(repo.dispose);
  return (fixture, client, repo);
}

void main() {
  test(
    'actual v0.16 HTTPS: post-pairing exact grant, lexical pages, parent/assignee and denied scopes',
    () async {
      final (fixture, client, preGrant) = await _paired();
      final target = fixture.projectTarget, scope = target.scope;
      expect(scope.projectId, fixture.projectId('project_id'));
      expect(await client.listChats(), hasLength(2));
      // Bootstrap metadata names the target; neither chat grant nor pairing grants organizer.
      await expectLater(
        preGrant.load(scope, ProjectOrganizerKind.goal, limit: 20),
        throwsA(failure(ProjectOrganizerFailureKind.revoked)),
      );
      expect(preGrant.scopeStamp(scope), isNull);
      expect(client.activeSession, isNotNull);
      await fixture.command('grant_project');
      // Old denied provider is not silently re-enabled. Create fresh explicit target.
      await expectLater(
        preGrant.load(scope, ProjectOrganizerKind.goal, limit: 20),
        throwsA(failure(ProjectOrganizerFailureKind.invalidScope)),
      );
      final repo = client.openProjectOrganizerReadFixture(target);
      addTearDown(repo.dispose);
      final goalId = fixture.recordId('goal_id'),
          taskId = fixture.recordId('task_id'),
          secondId = fixture.recordId('second_task_id'),
          subtaskId = fixture.recordId('subtask_id');
      final goal = (await repo.load(
        scope,
        ProjectOrganizerKind.goal,
        limit: 20,
      )).items.single;
      expect(goal.id, goalId);
      expect(goal.assignee, ProjectOrganizerAssignee.user);
      expect(goal.progress!.total, 2);
      expect(goal.creator, 'owner-local');
      final first = await repo.load(scope, ProjectOrganizerKind.task, limit: 1);
      expect(first.hasMore, true);
      expect(first.nextCursor, first.items.single.id);
      final second = await repo.load(
        scope,
        ProjectOrganizerKind.task,
        limit: 1,
        cursor: first.nextCursor,
      );
      expect(second.hasMore, false);
      expect(
        second.items.single.id.compareTo(first.items.single.id),
        greaterThan(0),
      );
      expect(
        {first.items.single.id, second.items.single.id},
        {taskId, secondId},
      );
      expect(first.items.single.title, second.items.single.title);
      final mine = (await repo.load(
        scope,
        ProjectOrganizerKind.task,
        limit: 20,
        assignee: ProjectOrganizerAssignee.user,
        status: ProjectOrganizerStatus.todo,
      )).items.single;
      final assigned = (await repo.load(
        scope,
        ProjectOrganizerKind.task,
        limit: 20,
        assignee: ProjectOrganizerAssignee.assistant,
      )).items.single;
      expect(mine.id, secondId);
      expect(assigned.id, taskId);
      expect(assigned.creator, 'owner-local');
      expect(assigned.progress!.percent, 100);
      final goalDetail = await repo.detail(scope, (
        kind: ProjectOrganizerKind.goal,
        id: goalId,
      ));
      expect(goalDetail.key, goal.key);
      final children = await repo.load(
        scope,
        ProjectOrganizerKind.task,
        parentId: goalId,
        limit: 20,
      );
      expect(children.items.map((row) => row.id).toSet(), {taskId, secondId});
      expect(children.items.every((row) => row.goalId == goalId), true);
      final task = await repo.detail(scope, (
        kind: ProjectOrganizerKind.task,
        id: taskId,
      ));
      final step = (await repo.load(
        scope,
        ProjectOrganizerKind.subtask,
        parentId: taskId,
        limit: 20,
      )).items.single;
      expect(step.id, subtaskId);
      expect(step.status, ProjectOrganizerStatus.done);
      expect(step.assignee, isNull);
      expect(step.progress, isNull);
      expect(step.inheritedAssignee, task.assignee);
      expect(step.parentRevision, task.revision);
      final detail = await repo.detail(scope, (
        kind: ProjectOrganizerKind.subtask,
        id: subtaskId,
      ), parentId: taskId);
      expect(detail.key, step.key);
      expect(detail.taskId, taskId);
      for (final name in ['denied_project_id', 'unenrolled_project_id']) {
        await expectLater(
          repo.load(
            ProjectOrganizerScope(fixture.projectId(name)),
            ProjectOrganizerKind.goal,
            limit: 20,
          ),
          throwsA(failure(ProjectOrganizerFailureKind.invalidScope)),
        );
      }
      await expectLater(
        repo.detail(scope, (
          kind: ProjectOrganizerKind.goal,
          id: fixture.recordId('foreign_goal_id'),
        )),
        throwsA(failure(ProjectOrganizerFailureKind.notFound)),
      );
      await expectLater(
        repo.detail(scope, (
          kind: ProjectOrganizerKind.task,
          id: fixture.recordId('foreign_task_id'),
        )),
        throwsA(failure(ProjectOrganizerFailureKind.notFound)),
      );
      await expectLater(
        repo.load(
          scope,
          ProjectOrganizerKind.task,
          parentId: fixture.recordId('foreign_goal_id'),
          limit: 20,
        ),
        throwsA(failure(ProjectOrganizerFailureKind.notFound)),
      );
      await expectLater(
        repo.detail(scope, (
          kind: ProjectOrganizerKind.subtask,
          id: fixture.recordId('foreign_subtask_id'),
        ), parentId: taskId),
        throwsA(failure(ProjectOrganizerFailureKind.notFound)),
      );
      await expectLater(
        repo.detail(scope, (
          kind: ProjectOrganizerKind.subtask,
          id: subtaskId,
        ), parentId: secondId),
        throwsA(failure(ProjectOrganizerFailureKind.notFound)),
      );
      expect(repo.scopeStamp(scope), isNotNull);
      await fixture.command('revoke_project');
      await expectLater(
        repo.load(scope, ProjectOrganizerKind.task, limit: 20),
        throwsA(failure(ProjectOrganizerFailureKind.revoked)),
      );
      expect(repo.scopeStamp(scope), isNull);
      expect(await client.listChats(), hasLength(2));
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );
  test(
    'actual v0.16 HTTPS: full device revoke clears exact project and paired chat',
    () async {
      final (fixture, client, repo) = await _paired();
      await fixture.command('grant_project');
      final scope = fixture.projectTarget.scope;
      await repo.load(scope, ProjectOrganizerKind.goal, limit: 20);
      await fixture.command('revoke');
      await expectLater(
        repo.load(scope, ProjectOrganizerKind.goal, limit: 20),
        throwsA(failure(ProjectOrganizerFailureKind.revoked)),
      );
      expect(repo.scopeStamp(scope), isNull);
      expect(client.activeSession, isNull);
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );
  test(
    'actual v0.16 HTTPS: session expiry denies subsequent project reads',
    () async {
      final (fixture, client, repo) = await _paired();
      await fixture.command('grant_project');
      final scope = fixture.projectTarget.scope;
      await repo.load(scope, ProjectOrganizerKind.goal, limit: 20);
      await fixture.command('expire');
      await expectLater(
        repo.load(scope, ProjectOrganizerKind.goal, limit: 20),
        throwsA(failure(ProjectOrganizerFailureKind.revoked)),
      );
      expect(repo.scopeStamp(scope), isNull);
      expect(client.activeSession, isNull);
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
