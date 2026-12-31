import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/data/native_request_key_lease_bridge.dart';
import 'package:familiar/features/mobile_pairing/data/request_proof_codec.dart';
import 'package:familiar/features/mobile_pairing/data/request_key_lease_codec.dart';
import 'package:familiar/features/mobile_pairing/data/request_proof_https_fixture.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/mobile_pairing/data/delegated_read_lab_port.dart';
import 'package:familiar/features/mobile_pairing/presentation/delegated_read_lab_bloc.dart';
import 'package:familiar/features/mobile_pairing/presentation/delegated_read_lab_screen.dart';

import 'workspace_widget_test.dart' show key, size, tap;

import 'support/pairing_crypto_fixture.dart';

final python = Platform.environment['FAMILIAR_PROOF_TLS_PYTHON'];
final script = Platform.environment['FAMILIAR_PROOF_TLS_HARNESS'];
final scriptSha = Platform.environment['FAMILIAR_PROOF_TLS_HARNESS_SHA256'];
final actualEnabled = python != null && script != null && scriptSha != null;
final delegatedScript = Platform.environment['FAMILIAR_DELEGATED_TLS_HARNESS'];
final delegatedSha =
    Platform.environment['FAMILIAR_DELEGATED_TLS_HARNESS_SHA256'];
final delegatedEnabled =
    python != null && delegatedScript != null && delegatedSha != null;
const delegatedSkip = 'Set exact private delegated TLS harness path and hash';
const skipReason =
    'Set exact private isolated Core proof TLS fixture paths and hash';
Matcher failure(PairingFailureKind kind) =>
    isA<PairingFailure>().having((e) => e.kind, 'kind', kind);

/// Mock OS signing port for actual wire tests: ephemeral software P-256 only.
/// No production platform method/channel or native authorization is enabled.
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
  _Harness(
    this.process,
    this.lines,
    this._stderr,
    this.key,
    this.data, {
    this.enrollmentKey,
    this.leasePlan,
  });
  final Process process;
  final StreamIterator<String> lines;
  final Future<void> _stderr;
  final FixtureP256Signer key;
  final FixtureP256Signer? enrollmentKey;
  final RequestKeyLeasePlan? leasePlan;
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

  static Future<_Harness> start({
    String certProfile = 'valid',
    bool delegated = false,
  }) async {
    final chosenScript = delegated ? delegatedScript! : script!;
    final chosenHash = delegated ? delegatedSha! : scriptSha!;
    if (sha256.convert(await File(chosenScript).readAsBytes()).toString() !=
        chosenHash) {
      throw StateError('Exact proof fixture hash mismatch');
    }
    final key = FixtureP256Signer();
    final requestKey = delegated ? FixtureP256Signer() : key;
    final process = await Process.start(python!, [
      '-B',
      chosenScript,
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
          if (delegated)
            'request_key_spki_b64url': pairingBase64Url(
              await requestKey.publicKeySpkiDer(),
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
      RequestKeyLeasePlan? lease;
      if (delegated) {
        final envelope = await _read(lines);
        if (envelope['phase'] != 'delegation' ||
            envelope.length != 3 ||
            envelope['signing_payload_b64url'] is! String ||
            envelope['possession_payload_b64url'] is! String) {
          throw StateError('Invalid private delegation envelope');
        }
        lease = RequestKeyLeasePlan.parse(
          decodePairingBase64Url(envelope['signing_payload_b64url'] as String),
          decodePairingBase64Url(
            envelope['possession_payload_b64url'] as String,
          ),
        );
        // Explicit fixture-only owner context: exact prior enrollment identity
        // and known synthetic scope. The private fixture pipe is authorized;
        // it does not represent a production trust or native signing service.
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        if (lease.enrollmentFingerprint != key.fingerprint ||
            lease.requestFingerprint != requestKey.fingerprint ||
            lease.deviceId != payload['device_id'] ||
            lease.generation != payload['generation'] ||
            lease.coreBindingDigest != payload['core_binding_sha256'] ||
            lease.readChatIds.length != 1 ||
            !lease.readChatIds.contains(1) ||
            lease.expiresAt <= now ||
            lease.expiresAt - now > 300) {
          throw StateError('Private delegation not bound to approved fixture');
        }
        process.stdin.writeln(
          jsonEncode({
            'enrollment_signature_b64url': pairingBase64Url(
              await key.signP256Sha256Der(lease.signingPayload),
            ),
            'possession_signature_b64url': pairingBase64Url(
              await requestKey.signP256Sha256Der(lease.possessionPayload),
            ),
          }),
        );
        await process.stdin.flush();
      }
      final ready = await _read(lines);
      if (ready['phase'] != 'ready' ||
          ready['actor_id'] != 'owner-local' ||
          ready['key_fingerprint'] != requestKey.fingerprint) {
        throw StateError('Wrong ready fixture identity');
      }
      final harness = _Harness(
        process,
        lines,
        stderr,
        requestKey,
        ready,
        enrollmentKey: delegated ? key : null,
        leasePlan: lease,
      );
      if (lease != null) {
        if (ready['enrollment_fingerprint'] != key.fingerprint) {
          throw StateError('Wrong enrollment identity');
        }
        lease.validate(
          harness.binding(),
          key.fingerprint,
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
        );
      }
      return harness;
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
    requestKeyExpiresAt: enrollmentKey != null
        ? field<int>('lease_expires_at')
        : null,
    readChatIds: grantOverride ?? readIds,
  );
  RequestProofHttpsFixture client(
    RequestProofLabSigner signer, {
    String? leafOverride,
    String? coreOverride,
    Set<int>? grantOverride,
    List<int>? trustOverride,
    DateTime Function()? clock,
  }) => HttpOverrides.runWithHttpOverrides(
    () => RequestProofHttpsFixture.trustedLoopback(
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
      clock: clock,
    ),
    _RealHttpOverrides(),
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
    final client = HttpOverrides.runWithHttpOverrides(
      () => HttpClient(context: context)..findProxy = (_) => 'DIRECT',
      _RealHttpOverrides(),
    );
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

class _RealHttpOverrides extends HttpOverrides {}

// The channel has no shipping native implementation. Only test software
// keys and the already-committed synthetic lease are available here.
const _nativeRequestChannel = MethodChannel(
  'tech.restoreinternet.familiar/request_key_lease_v1',
);

class _ApprovedFixturePort implements DelegatedReadLabPort {
  _ApprovedFixturePort(this.harness, this.signer)
    : _review = DelegatedReadReview(
        plan: harness.leasePlan!,
        binding: harness.binding(),
        enrollmentFingerprint: harness.enrollmentKey!.fingerprint,
        nowUnix: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      );
  final _Harness harness;
  final NativeRequestKeyLeaseBridge signer;
  final DelegatedReadReview _review;
  bool closed = false;
  int opens = 0;
  @override
  DelegatedReadReview? get review => closed ? null : _review;
  @override
  Future<DelegatedReadTransport> openApproved(
    DelegatedReadReview exactReview,
  ) async {
    if (closed || opens != 0 || !identical(exactReview, _review)) {
      throw const PairingFailure(PairingFailureKind.forbidden);
    }
    opens++;
    await signer.bindApprovedLease(
      plan: harness.leasePlan!,
      enrollmentFingerprint: harness.enrollmentKey!.fingerprint,
    );
    if (closed) throw const PairingFailure(PairingFailureKind.disposed);
    return harness.client(signer);
  }

  @override
  void invalidate() {
    closed = true;
    signer.close();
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
  test(
    'actual delegated Core session and scoped history, own revoke, no fallback',
    () async {
      final h = await _Harness.start(delegated: true);
      addTearDown(h.close);
      final signer = _RequestSigner(h.key);
      final client = h.client(signer);
      addTearDown(client.close);
      final session = await client.verifySession();
      expect(
        session.expiresAt.millisecondsSinceEpoch ~/ 1000,
        h.field<int>('lease_expires_at'),
      );
      final page = await client.loadMessages(h.readIds.single);
      expect(page.items.map((row) => row.id), [1, 3]);
      expect(await h.replay(signer), 401);
      await expectLater(
        client.loadMessages(h.foreignId),
        throwsA(failure(PairingFailureKind.forbidden)),
      );
      await client.revoke();
      expect(client.isOpen, isFalse);
      final again = h.client(_RequestSigner(h.key));
      addTearDown(again.close);
      await expectLater(
        again.verifySession(),
        throwsA(failure(PairingFailureKind.unauthorized)),
      );
    },
    skip: delegatedEnabled ? false : delegatedSkip,
  );

  test('actual delegated transport refuses enrolled key fallback', () async {
    final h = await _Harness.start(delegated: true);
    addTearDown(h.close);
    final enrolled = _RequestSigner(h.enrollmentKey!);
    final client = h.client(enrolled);
    addTearDown(client.close);
    await expectLater(
      client.verifySession(),
      throwsA(failure(PairingFailureKind.keyMismatch)),
    );
    expect(enrolled.signatures, 0);
    expect((await h.command('count'))['requests'], 1);
  }, skip: delegatedEnabled ? false : delegatedSkip);

  for (final action in [
    'revoke_grant',
    'owner_revoke_lease',
    'arm_revoke_before_publication',
    'arm_expire_before_publication',
  ]) {
    test('actual delegated TLS $action drops scoped history', () async {
      final h = await _Harness.start(delegated: true);
      addTearDown(h.close);
      final signer = _RequestSigner(
        h.key,
        afterSign: () async {
          final ack = await h.command(action);
          if (ack['ok'] != true) throw StateError('Fixture control failed');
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
      expect((await h.command('count'))['requests'], 2);
    }, skip: delegatedEnabled ? false : delegatedSkip);
  }
  test('actual delegated local lease expiry during mock OS signing emits no target', () async {
    final h = await _Harness.start(delegated: true);
    addTearDown(h.close);
    var now = DateTime.now();
    final signer = _RequestSigner(
      h.key,
      afterSign: () async {
        now = DateTime.fromMillisecondsSinceEpoch(
          h.field<int>('lease_expires_at') * 1000,
          isUtc: true,
        );
      },
    );
    final client = h.client(signer, clock: () => now);
    addTearDown(client.close);
    await expectLater(
      client.loadMessages(h.readIds.single),
      throwsA(failure(PairingFailureKind.expiredEnrollment)),
    );
    expect(client.isOpen, isFalse);
    expect((await h.command('count'))['requests'], 1);
  }, skip: delegatedEnabled ? false : delegatedSkip);

  test('actual delegated unrelated CA denied before HTTP', () async {
    final other = await _Harness.start(delegated: true);
    final unrelatedCa = List<int>.from(other.ca);
    await other.close();
    final h = await _Harness.start(delegated: true);
    addTearDown(h.close);
    final signer = _RequestSigner(h.key);
    final client = h.client(signer, trustOverride: unrelatedCa);
    addTearDown(client.close);
    await expectLater(client.verifySession(), throwsA(isA<PairingFailure>()));
    expect(signer.signatures, 0);
    expect((await h.command('count'))['requests'], 0);
  }, skip: delegatedEnabled ? false : delegatedSkip);

  for (final profile in ['wrong_san', 'expired', 'wrong_leaf']) {
    test('actual delegated TLS $profile denied before HTTP', () async {
      final h = await _Harness.start(
        delegated: true,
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
      expect((await h.command('count'))['requests'], 0);
    }, skip: delegatedEnabled ? false : delegatedSkip);
  }
  testWidgets(
    'actual Profile approval → mock platform key → delegated HTTPS history → server revoke',
    (tester) async {
      size(tester, const Size(390, 844));
      late _Harness h;
      var fixtureStarted = false;
      late _ApprovedFixturePort port;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      try {
        final ready = await tester.runAsync(() async {
          h = await _Harness.start(delegated: true);
          fixtureStarted = true;
          final binding = h.binding();
          String? operation;
          bool invalidated = false;
          final signer = NativeRequestKeyLeaseBridge(
            currentBinding: () => binding,
            approve: (plan) async => identical(plan, h.leasePlan),
          );
          messenger.setMockMethodCallHandler(_nativeRequestChannel, (
            call,
          ) async {
            final args = call.arguments as Map;
            if (call.method == 'bindApprovedLease') {
              expect(args['lease_payload'], h.leasePlan!.signingPayload);
              expect(
                args['possession_payload'],
                h.leasePlan!.possessionPayload,
              );
              expect(args['plan_sha256'], h.leasePlan!.digest);
              expect(operation, isNull);
              operation = args['operation_id'] as String;
              return {
                'operation_id': operation,
                'plan_sha256': h.leasePlan!.digest,
                'expires_at': h.leasePlan!.expiresAt,
                'public_spki_der': await h.key.publicKeySpkiDer(),
              };
            }
            expect(args['operation_id'], operation);
            if (call.method == 'invalidate') {
              invalidated = true;
              return {'operation_id': operation, 'invalidated': true};
            }
            if (call.method == 'signRequest') {
              expect(invalidated, false);
              final bytes = args['request_payload'] as Uint8List;
              final payload = ascii.decode(bytes);
              expect(
                payload.startsWith('Assistessa/Familiar/RequestProof/v1\u0000'),
                isTrue,
              );
              final fields = jsonDecode(payload.split('\u0000').last) as Map;
              return {
                'operation_id': operation,
                'nonce': fields['nonce'],
                'signature_der': await h.key.signP256Sha256Der(bytes),
              };
            }
            throw PlatformException(code: 'invalid');
          });
          port = _ApprovedFixturePort(h, signer);
          return true;
        });
        expect(ready, true);
        final access = DelegatedReadLabAccess(port: port);
        await tester.pumpWidget(
          RepositoryProvider.value(
            value: access,
            child: FamiliarApp(repository: DemoChatRepository()),
          ),
        );
        await tester.pumpAndSettle();
        await tap(tester, 'authDemoEntry');
        await tap(tester, 'authSkipDemoPin');
        await tap(tester, 'nav:profile');
        await tap(tester, 'profileDelegatedReadLab');
        expect(key('delegatedLabApprove'), findsOneWidget);
        expect(port.opens, 0);
        expect(await tester.runAsync(() => h.command('count')), {
          'phase': 'count',
          'requests': 0,
        });
        Future<void> act(String control, DelegatedLabStage finalStage) async {
          final ok = await tester.runAsync(() async {
            await tap(tester, control);
            final bloc = tester
                .element(find.byType(DelegatedReadLabScreen))
                .read<DelegatedReadLabBloc>();
            if (bloc.state.stage != finalStage) {
              await bloc.stream
                  .firstWhere((s) => s.stage == finalStage)
                  .timeout(const Duration(seconds: 15));
            }
            return true;
          });
          expect(ok, true);
          await tester.pumpAndSettle();
        }

        await act('delegatedLabApprove', DelegatedLabStage.connected);
        expect(port.opens, 1);
        await act('delegatedLabChat:1', DelegatedLabStage.connected);
        expect(find.text('Synthetic hello'), findsOneWidget);
        expect(find.text('Synthetic reply'), findsOneWidget);
        expect(find.text('Synthetic foreign sentinel'), findsNothing);
        expect(key('delegatedLabChat:2'), findsNothing);
        await act('delegatedLabRevoke', DelegatedLabStage.closed);
        expect(key('delegatedLabHistory:1'), findsNothing);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Server confirmed session revocation'),
          findsOneWidget,
        );
        expect(port.closed, true);
        expect(await tester.runAsync(() => port.signer.cleanupConfirmed), true);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        messenger.setMockMethodCallHandler(_nativeRequestChannel, null);
        if (fixtureStarted) {
          await tester.runAsync(() async {
            await h.close();
          });
        }
      }
    },
    skip: !delegatedEnabled,
  );
}
