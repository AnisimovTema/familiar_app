import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/mobile_pairing_fixture_client.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/pairing_crypto_fixture.dart';

final python = Platform.environment['FAMILIAR_CORE_TLS_PYTHON'];
final script = Platform.environment['FAMILIAR_CORE_TLS_HARNESS'];
final harnessSha = Platform.environment['FAMILIAR_CORE_TLS_HARNESS_SHA256'];
final enabled = python != null && script != null && harnessSha != null;
const skipReason =
    'Set the two FAMILIAR_CORE_TLS paths and FAMILIAR_CORE_TLS_HARNESS_SHA256 for the isolated Core fixture.';
Matcher failure(PairingFailureKind kind) =>
    isA<PairingFailure>().having((e) => e.kind, 'kind', kind);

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

class _WrongPrivateSigner implements DeviceKeySigner {
  _WrongPrivateSigner(this.approved, this.wrong);
  final FixtureP256Signer approved, wrong;
  @override
  Future<Uint8List> publicKeySpkiDer() => approved.publicKeySpkiDer();
  @override
  Future<Uint8List> signP256Sha256Der(Uint8List exactPayload) =>
      wrong.signP256Sha256Der(exactPayload);
}

MobilePairingFixtureClient _client(
  _Harness harness,
  FixtureBearerVault vault, {
  List<int>? trustOverride,
  DateTime Function()? clock,
}) {
  final ca = trustOverride ?? harness.caPem;
  final result = MobilePairingFixtureClient.trustedLoopback(
    origin: harness.origin,
    trustedCaPem: ca,
    approvedCaSha256: sha256.convert(ca).toString(),
    bearerStore: vault,
    clock: clock,
    requestTimeout: const Duration(seconds: 8),
  );
  addTearDown(result.dispose);
  return result;
}

Future<_Harness> _harness({
  bool textMock = true,
  String certificate = 'valid',
}) async {
  final result = await _Harness.start(
    textMock: textMock,
    certificate: certificate,
  );
  addTearDown(result.close);
  return result;
}

void main() {
  test(
    'actual Core HTTPS pairing exact proof, scoped chats/history, capability and self revoke',
    () async {
      final fixture = await _harness();
      final vault = FixtureBearerVault(), paired = _client(fixture, vault);
      final enrollment = fixture.enrollment();
      await expectLater(
        paired.exchange(enrollment),
        throwsA(failure(PairingFailureKind.keyUnavailable)),
      );
      await expectLater(
        paired.exchange(enrollment, signer: FixtureP256Signer()),
        throwsA(failure(PairingFailureKind.keyMismatch)),
      );
      final session = await paired.exchange(enrollment, signer: fixture.signer);
      expect(session.generation, 1);
      expect(session.actorId, 'owner-local');
      expect(session.deviceId == enrollment.deviceId, isTrue);
      expect(
        listEquals(fixture.signer.lastPayload, enrollment.signingPayload),
        isTrue,
      );
      expect(fixture.signer.signatures, 1);
      expect(
        vault.value != null && validPairingToken(vault.value!, 'asm2s_'),
        isTrue,
      );
      final verified = await paired.verifySession();
      expect(verified.chatCount, fixture.readIds.length);
      final chats = await paired.listChats();
      expect(chats.map((item) => item.id).toSet(), fixture.readIds.toSet());
      expect(chats.any((item) => item.id == fixture.foreignId), isFalse);
      await expectLater(
        paired.loadMessages(chatId: fixture.foreignId),
        throwsA(failure(PairingFailureKind.notFound)),
      );
      for (final id in fixture.readIds) {
        final page = await paired.loadMessages(chatId: id, limit: 1);
        expect(page.items, hasLength(1));
        expect(page.items.single.chatId, id);
        expect(page.items.single.content.contains('Synthetic'), isTrue);
        expect(
          page.items.single.content.contains(
            'FIXTURE_FOREIGN_CONTEXT_NOT_VISIBLE',
          ),
          isFalse,
        );
        final older = await paired.loadMessages(
          chatId: id,
          before: page.nextBefore,
          limit: 1,
        );
        expect(older.items, isEmpty);
        final capability = await paired.discoverConversation(chatId: id);
        expect(capability.canConverse, fixture.converseIds.contains(id));
        expect(capability.actionsAllowed, isFalse);
        expect(capability.mock, isTrue);
      }
      await paired.revoke();
      expect(paired.activeSession, isNull);
      expect(vault.value, isNull);
      await expectLater(
        paired.verifySession(),
        throwsA(failure(PairingFailureKind.unauthorized)),
      );
      await expectLater(
        paired.exchange(enrollment, signer: fixture.signer),
        throwsA(failure(PairingFailureKind.staleGeneration)),
      );
      expect(fixture.signer.signatures, 1);
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );

  test(
    'actual Core rejects unknown challenge and wrong cryptographic signature, no silent replay',
    () async {
      final fixture = await _harness();
      final real = fixture.enrollment();
      final wrong = fixtureEnrollment(
        origin: fixture.origin,
        caSha256: real.approvedCaSha256,
        fingerprint: fixture.signer.fingerprint,
        now: DateTime.now(),
        generation: real.generation,
        expiresAtUnix: real.expiresAtUnix,
        deviceId: real.deviceId,
        read: real.readChatIds,
        converse: real.converseChatIds,
        binding: real.coreBindingDigest,
      );
      final wrongCode = _client(fixture, FixtureBearerVault());
      await expectLater(
        wrongCode.exchange(wrong, signer: fixture.signer),
        throwsA(failure(PairingFailureKind.unauthorized)),
      );
      await expectLater(
        wrongCode.exchange(wrong, signer: fixture.signer),
        throwsA(failure(PairingFailureKind.staleGeneration)),
      );
      final bad = _client(fixture, FixtureBearerVault());
      final wrongSigner = _WrongPrivateSigner(
        fixture.signer,
        FixtureP256Signer(),
      );
      await expectLater(
        bad.exchange(real, signer: wrongSigner),
        throwsA(failure(PairingFailureKind.unauthorized)),
      );
      await expectLater(
        bad.exchange(real, signer: wrongSigner),
        throwsA(failure(PairingFailureKind.staleGeneration)),
      );
      final valid = _client(fixture, FixtureBearerVault());
      expect(
        (await valid.exchange(real, signer: fixture.signer)).generation,
        1,
      );
      await valid.revoke();
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );

  for (final command in ['revoke', 'expire']) {
    test(
      'actual Core owner $command invalidates bearer and client session',
      () async {
        final fixture = await _harness(textMock: false);
        final vault = FixtureBearerVault(), paired = _client(fixture, vault);
        await paired.exchange(fixture.enrollment(), signer: fixture.signer);
        await paired.listChats();
        await fixture.command(command);
        await expectLater(
          paired.verifySession(),
          throwsA(failure(PairingFailureKind.unauthorized)),
        );
        expect(paired.activeSession, isNull);
        expect(vault.value, isNull);
        await expectLater(
          paired.listChats(),
          throwsA(failure(PairingFailureKind.unauthorized)),
        );
      },
      skip: enabled ? false : skipReason,
      timeout: const Timeout(Duration(seconds: 90)),
    );
  }

  test(
    'local expiry and stale in-flight HTTPS read cannot publish',
    () async {
      final fixture = await _harness(textMock: false);
      var clock = DateTime.now();
      final vault = FixtureBearerVault(),
          paired = _client(fixture, vault, clock: () => clock);
      final session = await paired.exchange(
        fixture.enrollment(),
        signer: fixture.signer,
      );
      await paired.listChats();
      final pending = expectLater(
        paired.loadMessages(chatId: fixture.readIds.first),
        throwsA(failure(PairingFailureKind.unauthorized)),
      );
      clock = session.expiresAt;
      expect(paired.activeSession, isNull);
      await pending;
      expect(vault.value, isNull);
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );

  test(
    'actual TLS wrong CA rejected; challenge never reaches HTTP handler',
    () async {
      final target = await _harness(textMock: false),
          other = await _harness(textMock: false);
      final wrongVault = FixtureBearerVault(),
          wrong = _client(target, wrongVault, trustOverride: other.caPem);
      final enrollment = target.enrollment(trustOverride: other.caPem);
      await expectLater(
        wrong.exchange(enrollment, signer: target.signer),
        throwsA(failure(PairingFailureKind.network)),
      );
      expect(wrong.activeSession, isNull);
      expect(wrongVault.value, isNull);
      await expectLater(
        wrong.exchange(enrollment, signer: target.signer),
        throwsA(failure(PairingFailureKind.staleGeneration)),
      );
      final correct = _client(target, FixtureBearerVault());
      expect(
        (await correct.exchange(
          target.enrollment(),
          signer: target.signer,
        )).generation,
        1,
      );
      await correct.revoke();
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );

  for (final certificate in ['wrong_san', 'expired']) {
    test(
      'actual TLS $certificate leaf rejected despite correct explicit fixture CA',
      () async {
        final fixture = await _harness(
          textMock: false,
          certificate: certificate,
        );
        final vault = FixtureBearerVault(), paired = _client(fixture, vault);
        await expectLater(
          paired.exchange(fixture.enrollment(), signer: fixture.signer),
          throwsA(failure(PairingFailureKind.network)),
        );
        expect(paired.activeSession, isNull);
        expect(vault.value, isNull);
      },
      skip: enabled ? false : skipReason,
      timeout: const Timeout(Duration(seconds: 90)),
    );
  }
  test(
    'higher generation local envelope clears old authority before signing; stale read rejected',
    () async {
      final fixture = await _harness(textMock: false);
      final vault = FixtureBearerVault(), paired = _client(fixture, vault);
      final initial = fixture.enrollment();
      await paired.exchange(initial, signer: fixture.signer);
      await paired.listChats();
      final pending = expectLater(
        paired.loadMessages(chatId: fixture.readIds.first),
        throwsA(failure(PairingFailureKind.unauthorized)),
      );
      final nextKey = FixtureP256Signer();
      // Unregistered synthetic generation-2 input: only local authority
      // invalidation is tested. No generation-2 proof is sent to Core.
      final next = fixtureEnrollment(
        origin: fixture.origin,
        caSha256: initial.approvedCaSha256,
        fingerprint: nextKey.fingerprint,
        now: DateTime.now(),
        generation: 2,
        deviceId: initial.deviceId,
        read: initial.readChatIds,
        converse: initial.converseChatIds,
        binding: initial.coreBindingDigest,
      );
      await expectLater(
        paired.exchange(next),
        throwsA(failure(PairingFailureKind.keyUnavailable)),
      );
      await pending;
      expect(paired.activeSession, isNull);
      expect(vault.value, isNull);
      await expectLater(
        paired.exchange(initial, signer: fixture.signer),
        throwsA(failure(PairingFailureKind.staleGeneration)),
      );
      expect(nextKey.signatures, 0);
    },
    skip: enabled ? false : skipReason,
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
