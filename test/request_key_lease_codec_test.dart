import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:familiar/features/mobile_pairing/data/request_key_lease_codec.dart';
import 'package:familiar/features/mobile_pairing/data/request_proof_codec.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:flutter_test/flutter_test.dart';

final vector = jsonDecode(
  File('test/fixtures/request-key-lease-v1-public-dummy.json')
      .readAsStringSync(),
) as Map<String, dynamic>;
List<int> hex(String value) => [
  for (var i = 0; i < value.length; i += 2)
    int.parse(value.substring(i, i + 2), radix: 16),
];
RequestKeyLeasePlan fixture() => RequestKeyLeasePlan.parse(
  hex(vector['plan_payload_hex'] as String),
  hex(vector['possession_payload_hex'] as String),
);
RequestProofBinding binding({
  int? expiry = 1234567890,
  Set<int> chats = const {1, 42},
  String? fingerprint,
}) => RequestProofBinding(
  deviceId: 'mdv_DDDDDDDDDDDDDDDD',
  sessionId: 'mss_SSSSSSSSSSSSSSSS',
  generation: 1,
  keyFingerprint: fingerprint ?? '3' * 64,
  coreBindingDigest: '4' * 64,
  registryBindingDigest: '5' * 64,
  tlsLeafSha256: '6' * 64,
  bearerSha256: '7' * 64,
  sessionExpiresAt: 1234567990,
  requestKeyExpiresAt: expiry,
  readChatIds: chats,
);
final denied = isA<PairingFailure>();
void main() {
  test('public Python/Node lease canonical bytes and digest exact', () {
    final plan = fixture();
    expect(plan.signingPayload, hex(vector['plan_payload_hex'] as String));
    expect(
      plan.possessionPayload,
      hex(vector['possession_payload_hex'] as String),
    );
    expect(plan.digest, vector['plan_sha256']);
    plan.validate(binding(), '2' * 64, 1234567870);
    final copy = plan.signingPayload..[0] = 0;
    expect(copy, isNot(plan.signingPayload));
  });
  test('foreign lease, scope, expired or missing independent lease deny', () {
    final plan = fixture();
    for (final b in [
      binding(expiry: null),
      binding(expiry: 1234567880),
      binding(chats: {1}),
      binding(fingerprint: '9' * 64),
    ]) {
      expect(() => plan.validate(b, '2' * 64, 1234567870), throwsA(denied));
    }
    expect(
      () => plan.validate(binding(), '9' * 64, 1234567870),
      throwsA(denied),
    );
    expect(
      () => plan.validate(binding(), '2' * 64, 1234567890),
      throwsA(denied),
    );
    expect(
      () => plan.validate(binding(), '2' * 64, 1234567500),
      throwsA(denied),
    );
  });
  test('canonical plan rejects malformed fields, duplicate/unknown scope and domain mismatch', () {
    final original = Map<String, dynamic>.from(vector['fields'] as Map);
    for (final change in [
      {'version': 2},
      {'generation': true},
      {
        'read_chat_ids': [42, 1],
      },
      {
        'read_chat_ids': [1, 1],
      },
      {'enrollment_fingerprint': '3' * 64},
      {'actor_id': 'guest'},
      {'new_field': 'x'},
      {'expires_at': 1.5},
    ]) {
      final raw = jsonEncode(
        SplayTreeMap<String, dynamic>.from({...original, ...change}),
      );
      expect(
        () => RequestKeyLeasePlan.parse(
          ascii.encode('Assistessa/Familiar/RequestKeyLease/v1\u0000$raw'),
          ascii.encode('Assistessa/Familiar/RequestKeyPossession/v1\u0000$raw'),
        ),
        throwsA(denied),
      );
    }
    final plan = fixture();
    final duplicate = jsonEncode(SplayTreeMap<String, dynamic>.from(original))
        .replaceFirst('{', '{"version":1,');
    expect(
      () => RequestKeyLeasePlan.parse(
        ascii.encode('Assistessa/Familiar/RequestKeyLease/v1\u0000$duplicate'),
        ascii.encode(
          'Assistessa/Familiar/RequestKeyPossession/v1\u0000$duplicate',
        ),
      ),
      throwsA(denied),
    );
    expect(
      () => RequestKeyLeasePlan.parse(plan.signingPayload, plan.signingPayload),
      throwsA(denied),
    );
  });
  test('request challenge cannot exceed delegated expiry, original session unchanged', () {
    final b = binding();
    expect(b.sessionExpiresAt, 1234567990);
    expect(b.authorizationExpiresAt, 1234567890);
    final noLease = binding(expiry: null);
    expect(noLease.authorizationExpiresAt, noLease.sessionExpiresAt);
    final raw = <String, Object>{
      'version': 1,
      'nonce': '1' * 64,
      'method': 'GET',
      'route': '/v1/mobile/session',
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
      'expires_at': 1234567891,
    };
    final intent = RequestProofIntent('GET', '/v1/mobile/session', const []);
    expect(
      () => RequestProofChallenge.parse(raw).validate(intent, b, 1234567870),
      throwsA(denied),
    );
    RequestProofChallenge.parse({...raw, 'expires_at': 1234567890})
        .validate(intent, b, 1234567870);
  });
}
