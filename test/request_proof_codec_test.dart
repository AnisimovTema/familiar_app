import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/native_device_key_signer.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/data/request_proof_codec.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pairing_crypto_fixture.dart';

final vector = jsonDecode(
  File('test/fixtures/request-proof-v1-public-dummy.json').readAsStringSync(),
) as Map<String, dynamic>;
Map<Object?, Object?> fields() => Map.of(vector['fields'] as Map);
final intent = RequestProofIntent(
  'GET',
  '/v1/mobile/chats/42/messages',
  const [],
);
const now = 1234567870;
Matcher failure(PairingFailureKind kind) =>
    isA<PairingFailure>().having((r) => r.kind, 'kind', kind);

class _Signer implements RequestProofLabSigner {
  final fixture = FixtureP256Signer();
  Completer<void>? release;
  Completer<void> started = Completer<void>();
  Uint8List? overrideSignature;
  @override
  Future<Uint8List> publicKeySpkiDer() => fixture.publicKeySpkiDer();
  @override
  Future<Uint8List> signRequestP256Sha256Der(Uint8List exactPayload) async {
    started.complete();
    if (release != null) await release!.future;
    return overrideSignature ?? await fixture.signP256Sha256Der(exactPayload);
  }
}

RequestProofBinding binding(
  String fingerprint, {
  Set<int> chats = const {42},
  int generation = 1,
  int expires = now + 100,
}) => RequestProofBinding(
  deviceId: 'mdv_DDDDDDDDDDDDDDDD',
  sessionId: 'mss_SSSSSSSSSSSSSSSS',
  generation: generation,
  keyFingerprint: fingerprint,
  coreBindingDigest: '3' * 64,
  registryBindingDigest: '4' * 64,
  tlsLeafSha256: '5' * 64,
  bearerSha256: '6' * 64,
  sessionExpiresAt: expires,
  readChatIds: chats,
);
RequestProofChallenge challenge(
  String fingerprint, {
  Map<Object?, Object?> changes = const {},
}) => RequestProofChallenge.parse({
  ...fields(),
  'key_fingerprint': fingerprint,
  ...changes,
});

void main() {
  final python = Platform.environment['FAMILIAR_REQUEST_PROOF_PYTHON'];
  test(
    'Dart generated DER accepted by independent Python cryptography',
    () async {
      final signer = _Signer();
      final fp = signer.fixture.fingerprint;
      final b = binding(fp);
      final c = challenge(fp);
      final gate = RequestProofLabGate(
        currentBinding: () => b,
        nowUnix: () => now,
        signer: signer,
        approve: (_) async => true,
      );
      final proof = await gate.sign(c, intent);
      // Public, ephemeral synthetic key/payload/signature only; no bearer exists.
      final result = await Process.run(python!, [
        '-B',
        '-c',
        r"""
import base64, json, sys, hashlib
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.exceptions import InvalidSignature
def dec(s):
    return base64.urlsafe_b64decode(s + '=' * (-len(s) % 4))
spki, payload, sig = map(dec, sys.argv[1:4])
key = serialization.load_der_public_key(spki)
assert isinstance(key.curve, ec.SECP256R1)
prefix = b'Assistessa/Familiar/RequestProof/v1\0'
assert payload.startswith(prefix)
fields = json.loads(payload[len(prefix):])
assert payload == prefix + json.dumps(fields, sort_keys=True, ensure_ascii=True, separators=(',', ':')).encode('ascii')
assert fields['key_fingerprint'] == hashlib.sha256(spki).hexdigest()
key.verify(sig, payload, ec.ECDSA(hashes.SHA256()))
try:
    key.verify(sig, payload + b'!', ec.ECDSA(hashes.SHA256()))
except InvalidSignature:
    pass
else:
    raise AssertionError('tampered payload accepted')
""",
        pairingBase64Url(await signer.publicKeySpkiDer()),
        pairingBase64Url(c.canonicalPayload),
        proof,
      ]);
      expect(result.exitCode, 0);
    },
    skip: python == null
        ? 'Set explicit synthetic Python cryptography path'
        : false,
  );

  test('public Python dummy canonical bytes and SHA exactly match', () {
    final raw = fields();
    final parsed = RequestProofChallenge.parse(raw);
    final bytes = parsed.canonicalPayload;
    expect(
      bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join(),
      vector['signing_payload_hex'],
    );
    expect(sha256.convert(bytes).toString(), vector['signing_payload_sha256']);
    raw['route'] = '/v1/mobile/session';
    bytes[0] = 0;
    expect(
      sha256.convert(parsed.canonicalPayload).toString(),
      vector['signing_payload_sha256'],
    );
    expect(
      () => parsed.validate(intent, binding('2' * 64), now + 20),
      throwsA(failure(PairingFailureKind.expiredEnrollment)),
    );
  });
  test('strict path, methods, body, field types and exact key set', () {
    for (final route in [
      '/v1/mobile/chats/042/messages',
      '/v1/mobile/chats/0/messages',
      '/v1/mobile/chats/42/messages?limit=1',
      '/v1/mobile/chats/42/messages#x',
      '/v1/mobile/chats/42/messages\n',
      '/v1/mobile/chats/%34%32/messages',
      '//v1/mobile/session',
      '/v1/mobile/session/me',
      '/v1/mobile/chats/9223372036854775808/messages',
    ]) {
      expect(
        () => RequestProofIntent('GET', route, const []),
        throwsA(failure(PairingFailureKind.invalidRequest)),
      );
    }
    for (final bad in [
      {'version': 1.0},
      {'generation': true},
      {'actor_id': 'guest'},
      {'nonce': 'A' * 64},
      {'body_sha256': '0' * 64},
      {'extra': 1},
      {'method': 'get'},
      {'device_id': 'mdv_DDDDDDDDDDDDDDDD\n'},
    ]) {
      expect(
        () => RequestProofChallenge.parse({...fields(), ...bad}),
        throwsA(failure(PairingFailureKind.invalidRequest)),
      );
    }
    expect(
      () => RequestProofIntent('POST', '/v1/mobile/session/revoke', [123, 125]),
      throwsA(failure(PairingFailureKind.invalidRequest)),
    );
    expect(
      RequestProofIntent('POST', '/v1/mobile/session/revoke', const []).chatId,
      isNull,
    );
    expect(
      RequestProofIntent('GET', '/v1/mobile/session', const []).chatId,
      isNull,
    );
    expect(
      () => RequestProofBinding.hashVolatileBearer('not-bearer'),
      throwsA(failure(PairingFailureKind.invalidRequest)),
    );
  });
  test(
    'fresh ephemeral P256 exact payload, tampered signatures, replay',
    () async {
      final signer = _Signer();
      final b = binding(signer.fixture.fingerprint);
      final c = challenge(signer.fixture.fingerprint);
      final gate = RequestProofLabGate(
        currentBinding: () => b,
        nowUnix: () => now,
        signer: signer,
        approve: (_) async => true,
      );
      final proof = await gate.sign(c, intent);
      final bytes = decodePairingBase64Url(proof);
      expect(proof, isNot(contains('=')));
      expect(
        verifyFixtureP256(
          await signer.publicKeySpkiDer(),
          c.canonicalPayload,
          bytes,
        ),
        isTrue,
      );
      final tampered = c.canonicalPayload..[0] = 0;
      expect(
        verifyFixtureP256(await signer.publicKeySpkiDer(), tampered, bytes),
        isFalse,
      );
      await expectLater(
        gate.sign(c, intent),
        throwsA(failure(PairingFailureKind.conflict)),
      );
      expect(signer.fixture.signatures, 1);
    },
  );
  test('scope, route and all independent identity binding mismatches deny before signing', () async {
    final signer = _Signer(), fp = signer.fixture.fingerprint;
    final b = binding(fp);
    final gate = RequestProofLabGate(
      currentBinding: () => b,
      nowUnix: () => now,
      signer: signer,
      approve: (_) async => true,
    );
    for (final changes in [
      {'device_id': 'mdv_FFFFFFFFFFFFFFFF'},
      {'session_id': 'mss_FFFFFFFFFFFFFFFF'},
      {'generation': 2},
      {'key_fingerprint': '0' * 64},
      {'core_binding_digest': '0' * 64},
      {'registry_binding_digest': '0' * 64},
      {'tls_leaf_sha256': '0' * 64},
      {'bearer_sha256': '0' * 64},
      {'route': '/v1/mobile/session'},
      {'route': '/v1/mobile/session/revoke', 'method': 'POST'},
    ]) {
      await expectLater(
        gate.sign(challenge(fp, changes: changes), intent),
        throwsA(failure(PairingFailureKind.forbidden)),
      );
    }
    final denied = binding(fp, chats: {});
    final otherGate = RequestProofLabGate(
      currentBinding: () => denied,
      nowUnix: () => now,
      signer: signer,
      approve: (_) async => true,
    );
    await expectLater(
      otherGate.sign(challenge(fp), intent),
      throwsA(failure(PairingFailureKind.forbidden)),
    );
    expect(signer.fixture.signatures, 0);
  });
  test(
    'default denial, expired/overlong nonce, session expiry and no retry',
    () async {
      final signer = _Signer(), fp = signer.fixture.fingerprint;
      final b = binding(fp);
      final gate = RequestProofLabGate(
        currentBinding: () => b,
        nowUnix: () => now,
        signer: signer,
      );
      for (final expiry in [now, now + 31]) {
        await expectLater(
          gate.sign(challenge(fp, changes: {'expires_at': expiry}), intent),
          throwsA(failure(PairingFailureKind.expiredEnrollment)),
        );
      }
      final short = binding(fp, expires: now + 1);
      final otherGate = RequestProofLabGate(
        currentBinding: () => short,
        nowUnix: () => now,
        signer: signer,
      );
      await expectLater(
        otherGate.sign(challenge(fp), intent),
        throwsA(failure(PairingFailureKind.expiredEnrollment)),
      );
      await expectLater(
        gate.sign(challenge(fp), intent),
        throwsA(failure(PairingFailureKind.forbidden)),
      );
      await expectLater(
        gate.sign(challenge(fp), intent),
        throwsA(failure(PairingFailureKind.conflict)),
      );
      expect(signer.fixture.signatures, 0);
    },
  );
  test(
    'expiry and invalidation during native-style pending result suppress proof',
    () async {
      for (final mode in ['expiry', 'close', 'rotation']) {
        final signer = _Signer()..release = Completer<void>();
        final fp = signer.fixture.fingerprint;
        RequestProofBinding? b = binding(fp);
        var clock = now;
        final gate = RequestProofLabGate(
          currentBinding: () => b,
          nowUnix: () => clock,
          signer: signer,
          approve: (_) async => true,
        );
        final pending = gate.sign(challenge(fp), intent);
        await signer.started.future;
        final expected = expectLater(
          pending,
          throwsA(
            failure(switch (mode) {
              'expiry' => PairingFailureKind.expiredEnrollment,
              'close' => PairingFailureKind.disposed,
              _ => PairingFailureKind.staleGeneration,
            }),
          ),
        );
        if (mode == 'expiry') clock += 20;
        if (mode == 'close') gate.close();
        if (mode == 'rotation') b = binding(fp, generation: 2);
        signer.release!.complete();
        await expected;
      }
    },
  );
  test(
    'unknown hardware remains unavailable; pairing domain never signs requests',
    () async {
      final b = binding('2' * 64);
      final gate = RequestProofLabGate(
        currentBinding: () => b,
        nowUnix: () => now,
        approve: (_) async => true,
      );
      await expectLater(
        gate.sign(challenge('2' * 64), intent),
        throwsA(failure(PairingFailureKind.keyUnavailable)),
      );
      final bridge = NativePairingKeyBridge();
      final pairing = bridge.bind(
        alias: 'familiar.pairing.v1.${'0' * 32}',
        expectedFingerprint: '2' * 64,
      );
      await expectLater(
        pairing.signP256Sha256Der(challenge('2' * 64).canonicalPayload),
        throwsA(failure(PairingFailureKind.invalidRequest)),
      );
    },
  );
}
