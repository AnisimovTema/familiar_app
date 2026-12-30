import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/native_device_key_signer.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pairing_crypto_fixture.dart';

const channel = MethodChannel('tech.restoreinternet.familiar/pairing_key_v1');
const alias = 'familiar.pairing.v1.0123456789abcdef0123456789abcdef';
TypeMatcher<PairingFailure> failure(PairingFailureKind kind) =>
    isA<PairingFailure>().having((e) => e.kind, 'kind', kind);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late FixtureP256Signer fixture;
  late Uint8List der;
  late Uint8List payload;
  late List<MethodCall> calls;
  late List<NativeKeyRequest> approvals;
  late NativePairingKeyBridge bridge;

  setUp(() async {
    fixture = FixtureP256Signer();
    der = await fixture.publicKeySpkiDer();
    payload = Uint8List.fromList(
      ascii.encode('Assistessa/Familiar/Pairing/v1\u0000{"fixture":true}'),
    );
    calls = [];
    approvals = [];
    bridge = NativePairingKeyBridge(
      authorize: (request) async {
        approvals.add(request);
        return true;
      },
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final args = call.arguments as Map;
      expect(args['alias'], alias);
      if (call.method != 'create') {
        expect(args['expected_fingerprint'], fixture.fingerprint);
      }
      switch (call.method) {
        case 'create':
          expect(args.keys, unorderedEquals(['alias']));
          return {'alias': alias, 'public_spki_der': der};
        case 'publicKey':
          expect(args.keys, unorderedEquals(['alias', 'expected_fingerprint']));
          return {'alias': alias, 'public_spki_der': der};
        case 'sign':
          expect(
            args.keys,
            unorderedEquals(['alias', 'expected_fingerprint', 'payload']),
          );
          return {
            'alias': alias,
            'public_spki_der': der,
            'signature_der': await fixture.signP256Sha256Der(
              args['payload'] as Uint8List,
            ),
          };
        case 'delete':
          expect(args.keys, unorderedEquals(['alias', 'expected_fingerprint']));
          return {'alias': alias, 'deleted': true};
      }
      throw PlatformException(code: 'invalid');
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'default deny never invokes platform or creates a key; binding is inert',
    () async {
      final denied = NativePairingKeyBridge();
      final signer = denied.bind(
        alias: alias,
        expectedFingerprint: fixture.fingerprint,
      );
      expect(calls, isEmpty);
      await expectLater(
        denied.create(alias),
        throwsA(failure(PairingFailureKind.forbidden)),
      );
      await expectLater(
        signer.publicKeySpkiDer(),
        throwsA(failure(PairingFailureKind.forbidden)),
      );
      await expectLater(
        signer.signP256Sha256Der(payload),
        throwsA(failure(PairingFailureKind.forbidden)),
      );
      await expectLater(
        denied.delete(alias: alias, expectedFingerprint: fixture.fingerprint),
        throwsA(failure(PairingFailureKind.forbidden)),
      );
      expect(calls, isEmpty);
    },
  );

  test(
    'explicit create, bound public and exact signed bytes, delete; only public/DER returned',
    () async {
      final key = await bridge.create(alias);
      expect(key.fingerprint, fixture.fingerprint);
      key.spkiDer[0] = 0xff;
      expect(key.spkiDer[0], 0x30);
      final signer = bridge.bind(
        alias: alias,
        expectedFingerprint: key.fingerprint,
      );
      final loaded = await signer.publicKeySpkiDer();
      expect(loaded, der);
      final signature = await signer.signP256Sha256Der(payload);
      expect(verifyFixtureP256(loaded, payload, signature), isTrue);
      expect(fixture.lastPayload, payload);
      expect(approvals.last.payloadSha256, sha256.convert(payload).toString());
      await bridge.delete(alias: alias, expectedFingerprint: key.fingerprint);
      expect(calls.map((c) => c.method), [
        'create',
        'publicKey',
        'sign',
        'delete',
      ]);
      expect(approvals.map((a) => a.operation), NativeKeyOperation.values);
    },
  );

  test(
    'works through exact pairing proof seam using verified envelope, never sends network',
    () async {
      final signer = bridge.bind(
        alias: alias,
        expectedFingerprint: fixture.fingerprint,
      );
      final enrollment = fixtureEnrollment(
        origin: Uri.parse('https://127.0.0.1:41234'),
        caSha256: 'b' * 64,
        fingerprint: fixture.fingerprint,
        now: DateTime.utc(2026, 12, 30),
        read: [17],
        converse: [],
      );
      final header = await makePairingProof(enrollment, signer);
      expect(
        verifyFixtureP256(
          der,
          enrollment.signingPayload,
          decodePairingBase64Url(header),
        ),
        isTrue,
      );
      expect(calls.map((c) => c.method), ['publicKey', 'sign']);
    },
  );

  test(
    'invalid alias/fingerprint/payload denied before consent and native call',
    () async {
      for (final bad in ['foreign.key', '$alias\n', alias.toUpperCase()]) {
        await expectLater(
          bridge.create(bad),
          throwsA(failure(PairingFailureKind.invalidRequest)),
        );
      }
      expect(
        () => bridge.bind(alias: alias, expectedFingerprint: 'bad'),
        throwsA(failure(PairingFailureKind.invalidRequest)),
      );
      final signer = bridge.bind(
        alias: alias,
        expectedFingerprint: fixture.fingerprint,
      );
      for (final bytes in [
        Uint8List(0),
        Uint8List(2049),
        Uint8List.fromList([1, 2, 3]),
      ]) {
        await expectLater(
          signer.signP256Sha256Der(bytes),
          throwsA(failure(PairingFailureKind.invalidRequest)),
        );
      }
      expect(calls, isEmpty);
      expect(approvals, isEmpty);
    },
  );

  test(
    'native wrong alias, invalid SPKI, or extra private field rejected',
    () async {
      for (final response in [
        {'alias': 'other', 'public_spki_der': der},
        {
          'alias': alias,
          'public_spki_der': Uint8List.fromList([0x30, 0x59]),
        },
        {'alias': alias, 'public_spki_der': der, 'private_key': 'forbidden'},
      ]) {
        messenger.setMockMethodCallHandler(channel, (_) async => response);
        await expectLater(
          bridge.create(alias),
          throwsA(failure(PairingFailureKind.protocol)),
        );
      }
    },
  );

  test('bound key mismatch prevents public read and sign return', () async {
    final other = FixtureP256Signer();
    final otherDer = await other.publicKeySpkiDer();
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => {
        'alias': alias,
        'public_spki_der': otherDer,
        if (call.method == 'sign')
          'signature_der': await other.signP256Sha256Der(payload),
      },
    );
    final signer = bridge.bind(
      alias: alias,
      expectedFingerprint: fixture.fingerprint,
    );
    await expectLater(
      signer.publicKeySpkiDer(),
      throwsA(failure(PairingFailureKind.keyMismatch)),
    );
    await expectLater(
      signer.signP256Sha256Der(payload),
      throwsA(failure(PairingFailureKind.keyMismatch)),
    );
  });

  test(
    'reject malformed or noncanonical DER signature from platform',
    () async {
      final signer = bridge.bind(
        alias: alias,
        expectedFingerprint: fixture.fingerprint,
      );
      for (final bad in [
        [0x30, 0x06, 0x02, 0x01, 0x80, 0x02, 0x01, 1],
        [0x30, 0x07, 0x02, 0x02, 0, 1, 0x02, 0x01, 1],
        [0x30, 0x06, 0x02, 0x01, 0, 0x02, 0x01, 1],
        [0x30, 0x06, 0x02, 0x01, 1, 0x02, 0x01, 1, 0],
      ]) {
        messenger.setMockMethodCallHandler(
          channel,
          (_) async => {
            'alias': alias,
            'public_spki_der': der,
            'signature_der': Uint8List.fromList(bad),
          },
        );
        await expectLater(
          signer.signP256Sha256Der(payload),
          throwsA(failure(PairingFailureKind.invalidSignature)),
        );
      }
    },
  );

  test(
    'native cancelled/unavailable/invalidated/mismatch/existing errors sanitized; no fallback',
    () async {
      final cases = {
        'cancelled': PairingFailureKind.forbidden,
        'denied': PairingFailureKind.forbidden,
        'unavailable': PairingFailureKind.keyUnavailable,
        'invalidated': PairingFailureKind.keyUnavailable,
        'missing': PairingFailureKind.keyUnavailable,
        'mismatch': PairingFailureKind.keyMismatch,
        'exists': PairingFailureKind.conflict,
      };
      var attempts = 0;
      for (final entry in cases.entries) {
        messenger.setMockMethodCallHandler(channel, (_) async {
          attempts++;
          throw PlatformException(
            code: entry.key,
            message: 'do not expose',
            details: 'do not expose',
          );
        });
        await expectLater(
          bridge.create(alias),
          throwsA(
            failure(entry.value).having(
              (e) => e.toString(),
              'sanitized',
              isNot(contains('do not expose')),
            ),
          ),
        );
      }
      expect(attempts, cases.length);
      messenger.setMockMethodCallHandler(channel, null);
      await expectLater(
        bridge.create(alias),
        throwsA(failure(PairingFailureKind.keyUnavailable)),
      );
      expect(fixture.signatures, 0);
    },
  );

  test(
    'consent denial on specific operation, concurrent call blocked without replay',
    () async {
      final decision = Completer<bool>();
      final waiting = NativePairingKeyBridge(authorize: (_) => decision.future);
      final first = waiting.create(alias);
      await expectLater(
        waiting.create(alias),
        throwsA(failure(PairingFailureKind.busy)),
      );
      final failed = expectLater(
        first,
        throwsA(failure(PairingFailureKind.forbidden)),
      );
      decision.complete(false);
      await failed;
      expect(calls, isEmpty);
    },
  );
}
