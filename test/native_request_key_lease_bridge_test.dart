import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:familiar/features/mobile_pairing/data/native_request_key_lease_bridge.dart';
import 'package:familiar/features/mobile_pairing/data/request_key_lease_codec.dart';
import 'package:familiar/features/mobile_pairing/data/request_proof_codec.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'request_key_lease_codec_test.dart' as v;
import 'support/pairing_crypto_fixture.dart';

const channel = MethodChannel(
  'tech.restoreinternet.familiar/request_key_lease_v1',
);
const now = 1234567870;
final failure = isA<PairingFailure>();

class MockNative {
  final signer = FixtureP256Signer();
  final calls = <String>[];
  String? operation;
  bool invalidated = false,
      wrongKey = false,
      wrongEcho = false,
      failCleanup = false;
  Completer<void>? bindWait, signWait;
  RequestKeyLeasePlan get plan {
    final fields = SplayTreeMap<String, dynamic>.from(v.vector['fields'] as Map)
      ..['request_fingerprint'] = signer.fingerprint;
    final doc = jsonEncode(fields);
    return RequestKeyLeasePlan.parse(
      ascii.encode('Assistessa/Familiar/RequestKeyLease/v1\u0000$doc'),
      ascii.encode('Assistessa/Familiar/RequestKeyPossession/v1\u0000$doc'),
    );
  }

  RequestProofBinding get binding => v.binding(fingerprint: signer.fingerprint);
  Future<Object?> handle(MethodCall call) async {
    calls.add(call.method);
    final args = call.arguments as Map;
    if (call.method == 'bindApprovedLease') {
      expect(args.keys.toSet(), {
        'operation_id',
        'lease_payload',
        'possession_payload',
        'plan_sha256',
        'session_expires_at',
      });
      expect(args['lease_payload'], plan.signingPayload);
      expect(args['possession_payload'], plan.possessionPayload);
      expect(args['plan_sha256'], plan.digest);
      operation = args['operation_id'] as String;
      await bindWait?.future;
      return {
        'operation_id': operation,
        'plan_sha256': plan.digest,
        'expires_at': plan.expiresAt,
        'public_spki_der': await (wrongKey ? FixtureP256Signer() : signer)
            .publicKeySpkiDer(),
      };
    }
    expect(args['operation_id'], operation);
    if (call.method == 'invalidate') {
      invalidated = true;
      return {'operation_id': operation, 'invalidated': !failCleanup};
    }
    if (call.method == 'signRequest') {
      expect(args.keys.toSet(), {'operation_id', 'request_payload'});
      final payload = args['request_payload'] as Uint8List;
      final fields =
          jsonDecode(ascii.decode(payload).split('\u0000').last) as Map;
      await signWait?.future;
      return {
        'operation_id': operation,
        'nonce': wrongEcho ? 'f' * 64 : fields['nonce'],
        'signature_der': await signer.signP256Sha256Der(payload),
      };
    }
    throw PlatformException(code: 'invalid');
  }
}

Uint8List request(
  RequestProofBinding b, {
  String nonce = '1',
  int chat = 1,
  int expiry = now + 10,
}) => RequestProofChallenge.parse({
  'version': 1,
  'nonce': nonce * 64,
  'method': 'GET',
  'route': '/v1/mobile/chats/$chat/messages',
  'body_sha256':
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
  'actor_id': 'owner-local',
  'device_id': b.deviceId,
  'session_id': b.sessionId,
  'generation': b.generation,
  'key_fingerprint': b.keyFingerprint,
  'core_binding_digest': b.coreBindingDigest,
  'registry_binding_digest': b.registryBindingDigest,
  'tls_leaf_sha256': b.tlsLeafSha256,
  'bearer_sha256': b.bearerSha256,
  'expires_at': expiry,
}).canonicalPayload;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockNative native;
  late RequestProofBinding? binding;
  late int time;
  late NativeRequestKeyLeaseBridge bridge;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    native = MockNative();
    binding = native.binding;
    time = now;
    messenger.setMockMethodCallHandler(channel, native.handle);
    bridge = NativeRequestKeyLeaseBridge(
      currentBinding: () => binding,
      approve: (_) async => true,
      clock: () =>
          DateTime.fromMillisecondsSinceEpoch(time * 1000, isUtc: true),
    );
  });
  tearDown(() async {
    bridge.close();
    await bridge.cleanupConfirmed;
    messenger.setMockMethodCallHandler(channel, null);
  });
  Future<void> bind() => bridge.bindApprovedLease(
    plan: native.plan,
    enrollmentFingerprint: '2' * 64,
  );
  test(
    'default denial never calls platform, and no unsigned lease binds',
    () async {
      final denied = NativeRequestKeyLeaseBridge(
        currentBinding: () => binding,
        clock: () => DateTime.fromMillisecondsSinceEpoch(now * 1000),
      );
      await expectLater(
        denied.bindApprovedLease(
          plan: native.plan,
          enrollmentFingerprint: '2' * 64,
        ),
        throwsA(failure),
      );
      expect(native.calls, isEmpty);
      await expectLater(
        bridge.bindApprovedLease(
          plan: native.plan,
          enrollmentFingerprint: '9' * 64,
        ),
        throwsA(failure),
      );
      expect(native.calls, isEmpty);
    },
  );
  test(
    'exact approved plan, request-only signature, duplicate nonce closes',
    () async {
      await bind();
      expect(bridge.isOpen, true);
      expect(
        await bridge.publicKeySpkiDer(),
        await native.signer.publicKeySpkiDer(),
      );
      final payload = request(binding!);
      expect(await bridge.signRequestP256Sha256Der(payload), isNotEmpty);
      await expectLater(
        bridge.signRequestP256Sha256Der(payload),
        throwsA(failure),
      );
      expect(bridge.isOpen, false);
      expect(await bridge.cleanupConfirmed, true);
      expect(native.calls, ['bindApprovedLease', 'signRequest', 'invalidate']);
    },
  );
  for (final bad in ['foreign', 'pairing', 'expired', 'malformed']) {
    test('rejects $bad before calling native signer', () async {
      await bind();
      final bytes = switch (bad) {
        'foreign' => request(binding!, chat: 9),
        'pairing' => native.plan.signingPayload,
        'expired' => request(binding!, expiry: now),
        _ => Uint8List.fromList([...request(binding!), 32]),
      };
      await expectLater(
        bridge.signRequestP256Sha256Der(bytes),
        throwsA(failure),
      );
      expect(bridge.isOpen, false);
      expect(await bridge.cleanupConfirmed, true);
      expect(native.calls, ['bindApprovedLease', 'invalidate']);
    });
  }
  test('wrong native key denied and cleanup reported separately', () async {
    native.wrongKey = true;
    native.failCleanup = true;
    await expectLater(bind(), throwsA(failure));
    expect(bridge.isOpen, false);
    expect(await bridge.cleanupConfirmed, false);
    expect(native.invalidated, true);
  });
  test(
    'close in flight bind tombstones operation; late response denied',
    () async {
      native.bindWait = Completer<void>();
      final opening = bind();
      await Future<void>.delayed(Duration.zero);
      expect(native.calls, ['bindApprovedLease']);
      bridge.close();
      expect(await bridge.cleanupConfirmed, true);
      native.bindWait!.complete();
      await expectLater(opening, throwsA(failure));
      expect(bridge.isOpen, false);
    },
  );
  for (final change in ['close', 'expiry', 'binding', 'echo']) {
    test('rejects late or foreign signature: $change', () async {
      await bind();
      native.signWait = Completer<void>();
      final signing = bridge.signRequestP256Sha256Der(request(binding!));
      await Future<void>.delayed(Duration.zero);
      if (change == 'close') bridge.close();
      if (change == 'expiry') time = native.plan.expiresAt;
      if (change == 'binding') binding = native.binding;
      if (change == 'echo') native.wrongEcho = true;
      native.signWait!.complete();
      await expectLater(signing, throwsA(failure));
      expect(bridge.isOpen, false);
      expect(await bridge.cleanupConfirmed, true);
    });
  }
}
