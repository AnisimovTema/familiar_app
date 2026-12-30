import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/mobile_pairing_fixture_client.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/pairing_crypto_fixture.dart';

final now = DateTime.fromMillisecondsSinceEpoch(1798590000 * 1000, isUtc: true);
final origin = Uri.parse('https://127.0.0.1:41234');
final ca = 'b' * 64;
Matcher failure(PairingFailureKind kind) =>
    isA<PairingFailure>().having((e) => e.kind, 'kind', kind);
final vector =
    jsonDecode(
          File('test/fixtures/mobile_pairing_v0.4.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

class _InvalidSigner implements DeviceKeySigner {
  _InvalidSigner(this.key);
  final Uint8List key;
  @override
  Future<Uint8List> publicKeySpkiDer() async => key;
  @override
  Future<Uint8List> signP256Sha256Der(Uint8List exactPayload) async =>
      Uint8List.fromList([1, 2, 3]);
}

void main() {
  test(
    'public Core offline P-256 DER vector verifies exact payload and tamper fails',
    () {
      final spki = decodePairingBase64Url(
        vector['public_key_spki_der'] as String,
      );
      final payload = decodePairingBase64Url(
        vector['signing_payload'] as String,
      );
      final signature = decodePairingBase64Url(
        vector['signature_der'] as String,
      );
      final tampered = decodePairingBase64Url(
        vector['tampered_signing_payload'] as String,
      );
      expect(sha256.convert(spki).toString(), vector['public_key_sha256']);
      expect(
        sha256.convert(payload).toString(),
        vector['signing_payload_sha256'],
      );
      expect(verifyFixtureP256(spki, payload, signature), isTrue);
      expect(verifyFixtureP256(spki, tampered, signature), isFalse);
      final changed = Uint8List.fromList(signature)
        ..[signature.length - 1] ^= 1;
      expect(verifyFixtureP256(spki, payload, changed), isFalse);
    },
  );

  test(
    'ephemeral test signer proves exact owner envelope bytes, DER and unpadded proof',
    () async {
      final signer = FixtureP256Signer();
      final enrollment = fixtureEnrollment(
        origin: origin,
        caSha256: ca,
        fingerprint: signer.fingerprint,
        now: now,
        read: [42, 17],
        converse: [17],
      );
      validatePairingEnvelope(enrollment, origin, ca, now);
      final proof = await makePairingProof(enrollment, signer);
      expect(proof.length, lessThanOrEqualTo(96));
      expect(proof.contains('='), isFalse);
      expect(listEquals(signer.lastPayload, enrollment.signingPayload), isTrue);
      expect(
        verifyFixtureP256(
          await signer.publicKeySpkiDer(),
          enrollment.signingPayload,
          decodePairingBase64Url(proof),
        ),
        isTrue,
      );
      expect(signer.signatures, 1);
      final copy = enrollment.signingPayload;
      copy[0] = 0;
      expect(listEquals(copy, enrollment.signingPayload), isFalse);
    },
  );

  test(
    'default deny signer; wrong key is rejected before signing; malformed proof never sent',
    () async {
      final signer = FixtureP256Signer(), wrong = FixtureP256Signer();
      final enrollment = fixtureEnrollment(
        origin: origin,
        caSha256: ca,
        fingerprint: signer.fingerprint,
        now: now,
      );
      await expectLater(
        makePairingProof(enrollment, const UnavailableDeviceKeySigner()),
        throwsA(failure(PairingFailureKind.keyUnavailable)),
      );
      await expectLater(
        makePairingProof(enrollment, wrong),
        throwsA(failure(PairingFailureKind.keyMismatch)),
      );
      expect(wrong.signatures, 0);
      await expectLater(
        makePairingProof(
          enrollment,
          _InvalidSigner(await signer.publicKeySpkiDer()),
        ),
        throwsA(failure(PairingFailureKind.invalidSignature)),
      );
    },
  );

  test(
    'wrong origin, CA, malformed old-code, key/grants/core binding and expiry rejected locally',
    () {
      final signer = FixtureP256Signer();
      PairingEnrollment make({
        Uri? approvedOrigin,
        String? approvedCa,
        String? bearer,
        int? expiration,
        int generation = 1,
        List<int> read = const [17],
        List<int> converse = const [17],
        Uint8List? payload,
        String? binding,
      }) => fixtureEnrollment(
        origin: approvedOrigin ?? origin,
        caSha256: approvedCa ?? ca,
        fingerprint: signer.fingerprint,
        now: now,
        bearer: bearer,
        expiresAtUnix: expiration,
        generation: generation,
        read: read,
        converse: converse,
        payload: payload,
        binding: binding,
      );
      expect(
        () => validatePairingEnvelope(
          make(approvedOrigin: Uri.parse('https://127.0.0.1:40000')),
          origin,
          ca,
          now,
        ),
        throwsA(failure(PairingFailureKind.originMismatch)),
      );
      expect(
        () => validatePairingEnvelope(
          make(approvedCa: 'c' * 64),
          origin,
          ca,
          now,
        ),
        throwsA(failure(PairingFailureKind.originMismatch)),
      );
      for (final invalid in [
        make(bearer: 'asm1e_${pairingBase64Url(randomBytes(32))}'),
        make(bearer: 'asm2e_${'x' * 42}='),
        make(generation: 0),
        make(read: [17, 17]),
        make(read: [17], converse: [42]),
        make(binding: 'bad'),
      ]) {
        expect(
          () => validatePairingEnvelope(invalid, origin, ca, now),
          throwsA(failure(PairingFailureKind.invalidEnrollment)),
        );
      }
      expect(
        () => validatePairingEnvelope(
          make(expiration: now.millisecondsSinceEpoch ~/ 1000),
          origin,
          ca,
          now,
        ),
        throwsA(failure(PairingFailureKind.expiredEnrollment)),
      );
      final valid = make();
      final payload = valid.signingPayload;
      // Payload is modified while the owner metadata remains unchanged.
      final changed = Uint8List.fromList(payload)..[0] = 0;
      expect(
        () => validatePairingEnvelope(
          make(bearer: valid.bearer, payload: changed),
          origin,
          ca,
          now,
        ),
        throwsA(failure(PairingFailureKind.invalidEnrollment)),
      );
      expect(
        () => validatePairingEnvelope(
          make(
            bearer: valid.bearer,
            payload: payload,
            read: [42],
            converse: [],
          ),
          origin,
          ca,
          now,
        ),
        throwsA(failure(PairingFailureKind.invalidEnrollment)),
      );
      expect(
        () => validatePairingEnvelope(
          make(bearer: valid.bearer, payload: payload, generation: 2),
          origin,
          ca,
          now,
        ),
        throwsA(failure(PairingFailureKind.invalidEnrollment)),
      );
    },
  );

  test(
    'TLS origin/CA preflight rejects insecure/remote/credentials/query without constructing transport',
    () {
      final fake = ascii.encode('not a certificate');
      final hash = sha256.convert(fake).toString();
      for (final uri in [
        'http://127.0.0.1:1234',
        'https://localhost:1234',
        'https://192.0.2.1:1234',
        'https://user@127.0.0.1:1234',
        'https://127.0.0.1:1234/path',
        'https://127.0.0.1:1234?token=bad',
      ]) {
        expect(
          () => MobilePairingFixtureClient.trustedLoopback(
            origin: Uri.parse(uri),
            trustedCaPem: fake,
            approvedCaSha256: hash,
            bearerStore: FixtureBearerVault(),
          ),
          throwsA(failure(PairingFailureKind.originMismatch)),
        );
      }
      expect(
        () => MobilePairingFixtureClient.trustedLoopback(
          origin: origin,
          trustedCaPem: fake,
          approvedCaSha256: 'c' * 64,
          bearerStore: FixtureBearerVault(),
        ),
        throwsA(failure(PairingFailureKind.originMismatch)),
      );
    },
  );
}
