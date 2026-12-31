import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/data/request_proof_codec.dart';
import 'package:familiar/features/mobile_pairing/data/request_proof_https_fixture.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pairing_crypto_fixture.dart';

final python = Platform.environment['FAMILIAR_PROOF_TLS_PYTHON'];
final script = Platform.environment['FAMILIAR_PROOF_TLS_HARNESS'];
final scriptSha = Platform.environment['FAMILIAR_PROOF_TLS_HARNESS_SHA256'];
final actualEnabled = python != null && script != null && scriptSha != null;
const skipReason =
    'Set exact private isolated Core proof TLS fixture paths and hash';
Matcher failure(PairingFailureKind kind) =>
    isA<PairingFailure>().having((e) => e.kind, 'kind', kind);

class _RequestSigner implements RequestProofLabSigner {
  _RequestSigner(this.key, {this.afterSign});
  final FixtureP256Signer key;
  final Future<void> Function()? afterSign;
  Uint8List? lastPayload, lastSignature;
  int signatures = 0;
  @override
  Future<Uint8List> publicKeySpkiDer() => key.publicKeySpkiDer();
  @override
  Future<Uint8List> signRequestP256Sha256Der(Uint8List exactPayload) async {
    signatures++;
    lastPayload = Uint8List.fromList(exactPayload);
    final sig = await key.signP256Sha256Der(exactPayload);
    lastSignature = Uint8List.fromList(sig);
    if (afterSign != null) await afterSign!();
    return sig;
  }
}

/// Private pipe only. No raw child output, bearer or key in test logs/files.
class _Harness {
  _Harness(this.process, this.lines, this._stderr, this.key, this.data);
  final Process process;
  final StreamIterator<String> lines;
  final Future<void> _stderr;
  final FixtureP256Signer key;
  Map<String, dynamic> data;
  bool _closed = false;
  static Future<Map<String, dynamic>> _read(
    StreamIterator<String> lines,
  ) async {
    if (!await lines.moveNext().timeout(const Duration(seconds: 30))) {
      throw StateError('Proof TLS fixture closed pipe');
    }
    try {
      final raw = lines.current;
      if (raw.length > 20000) throw StateError('Bound exceeded');
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) throw StateError('Record');
      return decoded;
    } catch (_) {
      throw StateError('Invalid proof fixture record');
    }
  }

  static Future<_Harness> start({String certProfile = 'valid'}) async {
    if (sha256.convert(await File(script!).readAsBytes()).toString() !=
        scriptSha) {
      throw StateError('Exact proof fixture hash mismatch');
    }
    final key = FixtureP256Signer();
    final process = await Process.start(python!, [
      '-B',
      script!,
      '--enable-synthetic-loopback',
    ]);
    final lines = StreamIterator(
      process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    final stderr = process.stderr.drain<void>();
    try {
      process.stdin.writeln(
        jsonEncode({
          'public_key_spki_b64url': pairingBase64Url(
            await key.publicKeySpkiDer(),
          ),
          'cert_profile': certProfile,
        }),
      );
      await process.stdin.flush();
      final enrollment = await _read(lines);
      if (enrollment['phase'] != 'enrollment' ||
          enrollment['signing_payload_b64url'] is! String) {
        throw StateError('Invalid enrollment step');
      }
      final bytes = decodePairingBase64Url(
        enrollment['signing_payload_b64url'] as String,
      );
      if (bytes.length > 2048) throw StateError('Enrollment bounds');
      final value = ascii.decode(bytes);
      const domain = 'Assistessa/Familiar/Pairing/v1\u0000';
      if (!value.startsWith(domain)) {
        throw StateError('Wrong enrollment purpose');
      }
      final payload = jsonDecode(value.substring(domain.length));
      if (payload is! Map ||
          payload['key_fingerprint'] != key.fingerprint ||
          payload['actor_id'] != 'owner-local') {
        throw StateError('Foreign fixture key or actor');
      }
      // This is the explicitly authorized synthetic enrollment fixture only.
      process.stdin.writeln(
        jsonEncode({
          'signature_b64url': pairingBase64Url(
            await key.signP256Sha256Der(bytes),
          ),
        }),
      );
      await process.stdin.flush();
      final ready = await _read(lines);
      if (ready['phase'] != 'ready' ||
          ready['actor_id'] != 'owner-local' ||
          ready['key_fingerprint'] != key.fingerprint) {
        throw StateError('Wrong ready fixture identity');
      }
      return _Harness(process, lines, stderr, key, ready);
    } catch (_) {
      await process.stdin.close();
      process.kill();
      await process.exitCode;
      await lines.cancel();
      await stderr;
      throw StateError('Synthetic proof TLS fixture bootstrap failed');
    }
  }

  T field<T>(String name) {
    final value = data[name];
    if (value is! T) throw StateError('Invalid bootstrap field');
    return value;
  }

  Uri get origin => Uri.parse(field<String>('base_url'));
  List<int> get ca => utf8.encode(field<String>('ca_pem'));
  String get bearer => field<String>('bearer');
  Set<int> get readIds => field<List>('read_chat_ids').cast<int>().toSet();
  int get foreignId => field<int>('foreign_chat_id');
  RequestProofBinding binding({
    String? leafOverride,
    String? coreOverride,
    Set<int>? grantOverride,
  }) => RequestProofBinding(
    deviceId: field<String>('device_id'),
    sessionId: field<String>('session_id'),
    generation: field<int>('generation'),
    keyFingerprint: key.fingerprint,
    coreBindingDigest: coreOverride ?? field<String>('core_binding_digest'),
    registryBindingDigest: field<String>('registry_binding_digest'),
    tlsLeafSha256: leafOverride ?? field<String>('tls_leaf_sha256'),
    bearerSha256: RequestProofBinding.hashVolatileBearer(bearer),
    sessionExpiresAt: field<int>('expires_at'),
    readChatIds: grantOverride ?? readIds,
  );
  RequestProofHttpsFixture client(
    _RequestSigner signer, {
    String? leafOverride,
    String? coreOverride,
    Set<int>? grantOverride,
    List<int>? trustOverride,
  }) => RequestProofHttpsFixture.trustedLoopback(
    enabled: true,
    origin: origin,
    trustedCaPem: trustOverride ?? ca,
    approvedCaSha256: trustOverride == null
        ? field<String>('ca_sha256')
        : sha256.convert(trustOverride).toString(),
    binding: binding(
      leafOverride: leafOverride,
      coreOverride: coreOverride,
      grantOverride: grantOverride,
    ),
    volatileBearer: bearer,
    signer: signer,
    approve: (_) async => true,
  );

  Future<Map<String, dynamic>> command(String command) async {
    process.stdin.writeln(jsonEncode({'command': command}));
    await process.stdin.flush();
    return _read(lines);
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    data = {};
    try {
      await command('stop');
    } catch (_) {
      // EOF and bounded process disposal below are independent cleanup.
    } finally {
      await process.stdin.close();
      try {
        final code = await process.exitCode.timeout(
          const Duration(seconds: 10),
        );
        if (code != 0) throw StateError('Fixture exit not clean');
      } on TimeoutException {
        process.kill();
        await process.exitCode;
        throw StateError('Fixture shutdown timed out');
      } finally {
        await lines.cancel();
        await _stderr;
      }
    }
  }

  /// Dedicated adversarial test only, never in the app adapter. Send the
  /// previously consumed proof once to the same actual pinned TLS server.
  Future<int> replay(_RequestSigner signer) async {
    final text = ascii.decode(signer.lastPayload!);
    final fields = jsonDecode(
      text.substring('Assistessa/Familiar/RequestProof/v1\u0000'.length),
    ) as Map;
    final context = SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificatesBytes(ca);
    final leaf = field<String>('tls_leaf_sha256');
    final client = HttpClient(context: context)..findProxy = (_) => 'DIRECT';
    client.connectionFactory = (uri, proxyHost, proxyPort) async {
      if (uri.host != origin.host ||
          uri.port != origin.port ||
          uri.scheme != 'https' ||
          proxyHost != null ||
          proxyPort != null) {
        throw StateError('Fixture target mismatch');
      }
      final task = await SecureSocket.startConnect(
        uri.host,
        uri.port,
        context: context,
      );
      final verified = task.socket.then<Socket>((socket) {
        if (socket.peerCertificate == null ||
            sha256.convert(socket.peerCertificate!.der).toString() != leaf) {
          socket.destroy();
          throw StateError('Fixture leaf mismatch');
        }
        return socket;
      });
      return ConnectionTask.fromSocket<Socket>(verified, task.cancel);
    };
    try {
      final request = await client.openUrl(
        fields['method'] as String,
        origin.replace(path: fields['route'] as String),
      );
      request.followRedirects = false;
      request.contentLength = 0;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearer');
      request.headers.set('X-Assistessa-Proof-Version', '1');
      request.headers.set(
        'X-Assistessa-Proof-Nonce',
        fields['nonce'] as String,
      );
      request.headers.set(
        'X-Assistessa-Request-Proof',
        pairingBase64Url(signer.lastSignature!),
      );
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    } finally {
      client.close(force: true);
    }
  }
}

void main() {
  test('fixture transport disabled by default; unsafe origin and token blocked before connect', () {
    final key = FixtureP256Signer();
    final signer = _RequestSigner(key);
    final token = 'asm2s_${pairingBase64Url(randomBytes(32))}';
    final b = RequestProofBinding(
      deviceId: 'mdv_DDDDDDDDDDDDDDDD',
      sessionId: 'mss_SSSSSSSSSSSSSSSS',
      generation: 1,
      keyFingerprint: key.fingerprint,
      coreBindingDigest: '3' * 64,
      registryBindingDigest: '4' * 64,
      tlsLeafSha256: '5' * 64,
      bearerSha256: RequestProofBinding.hashVolatileBearer(token),
      sessionExpiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300,
      readChatIds: {1},
    );
    final nonexistentTrust = [1, 2, 3];
    RequestProofHttpsFixture attempt(
      bool enabled,
      String origin,
      String bearer,
    ) => RequestProofHttpsFixture.trustedLoopback(
      enabled: enabled,
      origin: Uri.parse(origin),
      trustedCaPem: nonexistentTrust,
      approvedCaSha256: sha256.convert(nonexistentTrust).toString(),
      binding: b,
      volatileBearer: bearer,
      signer: signer,
      approve: (_) async => true,
    );
    expect(
      () => attempt(false, 'https://127.0.0.1:1234', token),
      throwsA(failure(PairingFailureKind.forbidden)),
    );
    expect(
      () => attempt(true, 'http://127.0.0.1:1234', token),
      throwsA(failure(PairingFailureKind.originMismatch)),
    );
    expect(
      () => attempt(true, 'https://localhost:1234', token),
      throwsA(failure(PairingFailureKind.originMismatch)),
    );
    expect(
      () => attempt(
        true,
        'https://127.0.0.1:1234',
        'asm2s_${pairingBase64Url(randomBytes(32))}',
      ),
      throwsA(failure(PairingFailureKind.forbidden)),
    );
  });

  test('actual Core TLS owner session, exact personal history, replay denied and own revoke', () async {
    final h = await _Harness.start();
    addTearDown(h.close);
    final signer = _RequestSigner(h.key);
    final client = h.client(signer);
    addTearDown(client.close);
    final session = await client.verifySession();
    expect(session.deviceId, h.field<String>('device_id'));
    expect(session.sessionId, h.field<String>('session_id'));
    final chatId = h.readIds.single;
    final page = await client.loadMessages(chatId);
    expect(page.items.map((row) => row.id), [1, 3]);
    expect(page.items.every((m) => m.chatId == chatId), isTrue);
    expect(page.nextBefore, isNull);
    expect(await h.replay(signer), 401);
    await expectLater(
      client.loadMessages(h.foreignId),
      throwsA(failure(PairingFailureKind.forbidden)),
    );
    await client.revoke();
    expect(client.isOpen, isFalse);
    await expectLater(
      client.verifySession(),
      throwsA(failure(PairingFailureKind.unauthorized)),
    );
    expect(signer.signatures, 3);
    final revokedSigner = _RequestSigner(h.key);
    final revokedClient = h.client(revokedSigner);
    addTearDown(revokedClient.close);
    await expectLater(
      revokedClient.verifySession(),
      throwsA(failure(PairingFailureKind.unauthorized)),
    );
    expect(revokedSigner.signatures, 0);
  }, skip: actualEnabled ? false : skipReason);

  test(
    'actual Core rejects foreign chat even if local synthetic binding is wrong',
    () async {
      final h = await _Harness.start();
      addTearDown(h.close);
      final signer = _RequestSigner(h.key);
      final client = h.client(
        signer,
        grantOverride: {...h.readIds, h.foreignId},
      );
      addTearDown(client.close);
      await expectLater(
        client.loadMessages(h.foreignId),
        throwsA(failure(PairingFailureKind.unauthorized)),
      );
      expect(signer.signatures, 0);
      expect(client.isOpen, isFalse);
    },
    skip: actualEnabled ? false : skipReason,
  );

  test('actual Core grant revocation after signature preparation suppresses history', () async {
    final h = await _Harness.start();
    addTearDown(h.close);
    final signer = _RequestSigner(
      h.key,
      afterSign: () async {
        final ack = await h.command('revoke_grant');
        if (ack['phase'] != 'revoked' || ack['ok'] != true) {
          throw StateError('No grant revoke acknowledgment');
        }
      },
    );
    final client = h.client(signer);
    addTearDown(client.close);
    await expectLater(
      client.loadMessages(h.readIds.single),
      throwsA(failure(PairingFailureKind.unauthorized)),
    );
    expect(signer.signatures, 1);
    expect(client.isOpen, isFalse);
  }, skip: actualEnabled ? false : skipReason);

  test(
    'actual challenge with wrong independent Core binding never signs',
    () async {
      final h = await _Harness.start();
      addTearDown(h.close);
      final signer = _RequestSigner(h.key);
      final client = h.client(signer, coreOverride: '0' * 64);
      addTearDown(client.close);
      await expectLater(
        client.verifySession(),
        throwsA(failure(PairingFailureKind.forbidden)),
      );
      expect(signer.signatures, 0);
      expect(client.isOpen, isFalse);
      expect((await h.command('count'))['requests'], 1);
    },
    skip: actualEnabled ? false : skipReason,
  );

  test('actual challenge in flight, local close before signature return emits no signed request', () async {
    final h = await _Harness.start();
    addTearDown(h.close);
    late RequestProofHttpsFixture client;
    final signer = _RequestSigner(
      h.key,
      afterSign: () async {
        client.close();
      },
    );
    client = h.client(signer);
    addTearDown(client.close);
    await expectLater(
      client.loadMessages(h.readIds.single),
      throwsA(failure(PairingFailureKind.disposed)),
    );
    expect(client.isOpen, isFalse);
    expect((await h.command('count'))['requests'], 1);
  }, skip: actualEnabled ? false : skipReason);

  test('actual unrelated CA denied before any HTTP request', () async {
    final other = await _Harness.start();
    final unrelatedCa = List<int>.from(other.ca);
    await other.close();
    final h = await _Harness.start();
    addTearDown(h.close);
    final signer = _RequestSigner(h.key);
    final client = h.client(signer, trustOverride: unrelatedCa);
    addTearDown(client.close);
    await expectLater(client.verifySession(), throwsA(isA<PairingFailure>()));
    expect(signer.signatures, 0);
    expect(client.isOpen, isFalse);
    expect((await h.command('count'))['requests'], 0);
  }, skip: actualEnabled ? false : skipReason);

  for (final profile in ['wrong_san', 'expired', 'wrong_leaf']) {
    test('actual TLS $profile denied before signing', () async {
      final h = await _Harness.start(
        certProfile: profile == 'wrong_leaf' ? 'valid' : profile,
      );
      addTearDown(h.close);
      final signer = _RequestSigner(h.key);
      final client = h.client(
        signer,
        leafOverride: profile == 'wrong_leaf' ? '0' * 64 : null,
      );
      addTearDown(client.close);
      await expectLater(client.verifySession(), throwsA(isA<PairingFailure>()));
      expect(signer.signatures, 0);
      expect(client.isOpen, isFalse);
      expect((await h.command('count'))['requests'], 0);
    }, skip: actualEnabled ? false : skipReason);
  }
}
