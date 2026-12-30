import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/mobile_pairing_fixture_client.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/schedule/data/mobile_schedule_fixture_repository.dart';
import 'package:familiar/features/schedule/domain/schedule_read.dart';
import 'package:familiar/features/schedule/domain/schedule.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pairing_crypto_fixture.dart';

final python = Platform.environment['FAMILIAR_SCHEDULE_TLS_PYTHON'];
final script = Platform.environment['FAMILIAR_SCHEDULE_TLS_HARNESS'];
final harnessSha = Platform.environment['FAMILIAR_SCHEDULE_TLS_HARNESS_SHA256'];
final enabled = python != null && script != null && harnessSha != null;
const skipReason =
    'Set FAMILIAR_SCHEDULE_TLS_PYTHON, FAMILIAR_SCHEDULE_TLS_HARNESS and FAMILIAR_SCHEDULE_TLS_HARNESS_SHA256 for isolated Core schedule fixture.';
Matcher failure(ScheduleReadFailureKind kind) =>
    isA<ScheduleReadFailure>().having((e) => e.kind, 'kind', kind);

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

  ScheduleFixtureGrant get scheduleGrant =>
      ScheduleFixtureGrant.fromFixtureMetadata(
        _field<Map<String, dynamic>>('schedule_scope'),
      );
  int fixtureId(String name) {
    final value = _field<Map<String, dynamic>>('schedule_fixture')[name];
    if (value is! int || value < 1) {
      throw StateError('Invalid synthetic fixture identifier');
    }
    return value;
  }

  String fixtureDay(String name) {
    final value = _field<Map<String, dynamic>>('schedule_fixture')[name];
    if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      throw StateError('Invalid synthetic fixture date');
    }
    return value;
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

Future<(_Harness, MobilePairingFixtureClient, MobileScheduleFixtureRepository)>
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
  final repo = client.openScheduleReadFixture(fixture.scheduleGrant);
  addTearDown(repo.dispose);
  return (fixture, client, repo);
}

const personal = ScheduleReadScope.personal();

void main() {
  test(
    'actual Core schedule HTTPS: exact trigger/event distinction, paging, independent grant revoke',
    () async {
      final (fixture, client, repo) = await _paired();
      final reminders = await repo.load(
        personal,
        ScheduleKind.reminder,
        limit: 100,
      );
      final events = await repo.load(personal, ScheduleKind.event, limit: 100);
      expect(reminders.items, isNotEmpty);
      expect(events.items, isNotEmpty);
      for (final item in reminders.items) {
        expect(item.start, isNull);
        expect(item.trigger, isA<ScheduleReadInstant>());
        expect(item.reminderState!.name, item.status!.name);
        expect(item.end, isNull);
        expect(item.deadline, isNull);
        expect(item.recurrence, isNull);
        expect(item.origin, isNotNull);
      }
      for (final item in events.items) {
        expect(item.start, isA<ScheduleReadInstant>());
        expect(item.end, isNull);
        expect(item.deadline, isNull);
        expect(item.recurrence, isNull);
        expect(item.origin, isNotNull);
        if (item.status == ScheduleReadStatus.planned) {
          expect(item.trigger, isNull);
          expect(item.reminderState, ScheduleReminderState.none);
        }
        if (item.status == ScheduleReadStatus.cancelled) {
          expect(item.trigger, isNull);
          expect(item.reminderState, ScheduleReminderState.unknown);
        }
        if (item.status == ScheduleReadStatus.pending ||
            item.status == ScheduleReadStatus.delivered) {
          expect(
            (item.trigger as ScheduleReadInstant).instant,
            (item.start as ScheduleReadInstant).instant,
          );
        }
      }
      expect(
        events.items.map((row) => row.status),
        contains(ScheduleReadStatus.planned),
      );
      final all = await repo.calendar(personal, limit: 100);
      expect(all.items.map((i) => i.id).toSet(), {
        ...events.items.map((i) => i.id),
        ...reminders.items.map((i) => i.id),
      });
      final expectedIds = [
        'pending_reminder_id',
        'planned_event_id',
        'pending_event_id',
        'delivered_reminder_id',
        'cancelled_reminder_id',
        'cancelled_event_id',
        'delivered_event_id',
        'proposal_event_id',
      ].map((name) => '${fixture.fixtureId(name)}').toSet();
      expect(all.items.length, 8);
      expect(all.items.map((row) => row.id).toSet(), expectedIds);
      final proposed = all.items.singleWhere(
        (row) => row.id == '${fixture.fixtureId('proposal_event_id')}',
      );
      expect(proposed.origin, ScheduleReadOrigin.ownerProposal);
      for (final name in [
        'project_record_id',
        'unknown_record_id',
        'guest_record_id',
      ]) {
        final id = fixture.fixtureId(name);
        expect(expectedIds, isNot(contains('$id')));
        for (final kind in ScheduleKind.values) {
          await expectLater(
            repo.detail(personal, kind, id),
            throwsA(failure(ScheduleReadFailureKind.notFound)),
          );
        }
      }
      final firstDay = await repo.calendar(
        personal,
        limit: 20,
        fromDay: fixture.fixtureDay('first_day'),
        untilDay: fixture.fixtureDay('second_day'),
      );
      expect(
        firstDay.items.map((i) => i.id).toSet(),
        [
          'pending_reminder_id',
          'planned_event_id',
          'pending_event_id',
        ].map((name) => '${fixture.fixtureId(name)}').toSet(),
      );
      final selected = await repo.load(
        personal,
        ScheduleKind.event,
        limit: 20,
        state: ScheduleReadStatus.planned,
      );
      expect(
        selected.items.map((i) => i.status),
        everyElement(ScheduleReadStatus.planned),
      );
      final first = await repo.calendar(personal, limit: 1);
      expect(first.nextCursor, isNotNull);
      final second = await repo.calendar(
        personal,
        limit: 1,
        cursor: first.nextCursor,
      );
      expect(second.items.single.id, isNot(first.items.single.id));
      final row = events.items.first;
      final detail = await repo.detail(personal, row.kind, int.parse(row.id));
      expect(detail.id, row.id);
      expect(detail.status, row.status);
      expect(
        (detail.start as ScheduleReadInstant).sourceText,
        (row.start as ScheduleReadInstant).sourceText,
      );
      await expectLater(
        repo.load(
          const ScheduleReadScope.project(1),
          ScheduleKind.event,
          limit: 20,
        ),
        throwsA(failure(ScheduleReadFailureKind.invalidScope)),
      );
      await fixture.command('revoke_schedule');
      await expectLater(
        repo.load(personal, ScheduleKind.reminder, limit: 20),
        throwsA(failure(ScheduleReadFailureKind.revoked)),
      );
      expect(repo.scopeStamp(personal), isNull);
      expect(client.activeSession, isNotNull);
      expect(await client.listChats(), isNotEmpty);
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );
  test(
    'actual Core schedule HTTPS: full device revoke clears both read scopes',
    () async {
      final (fixture, client, repo) = await _paired();
      await repo.load(personal, ScheduleKind.event, limit: 20);
      await fixture.command('revoke');
      await expectLater(
        repo.load(personal, ScheduleKind.event, limit: 20),
        throwsA(failure(ScheduleReadFailureKind.revoked)),
      );
      expect(repo.scopeStamp(personal), isNull);
      expect(client.activeSession, isNull);
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
