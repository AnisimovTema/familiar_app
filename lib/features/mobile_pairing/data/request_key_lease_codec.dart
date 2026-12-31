import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../domain/mobile_pairing.dart';
import 'pairing_proof.dart';
import 'request_proof_codec.dart';

const _leaseDomain = 'Assistessa/Familiar/RequestKeyLease/v1\u0000';
const _possessionDomain = 'Assistessa/Familiar/RequestKeyPossession/v1\u0000';
final _hash = RegExp(r'^[a-f0-9]{64}$');
bool _validHash(Object? value) =>
    value is String && value.length == 64 && _hash.hasMatch(value);
Never _denied() => throw const PairingFailure(PairingFailureKind.forbidden);

/// Canonical proposed lease plan. Parsing is not owner approval and does
/// not confer native signing authority. No transport or hardware entrypoint.
final class RequestKeyLeasePlan {
  RequestKeyLeasePlan._(this._fields);
  final Map<String, Object> _fields;
  static const _keys = {
    'version',
    'nonce',
    'actor_id',
    'device_id',
    'session_id',
    'generation',
    'enrollment_fingerprint',
    'request_fingerprint',
    'core_binding_digest',
    'registry_binding_digest',
    'tls_leaf_sha256',
    'bearer_sha256',
    'read_chat_ids',
    'expires_at',
  };
  static const _digests = {
    'nonce',
    'enrollment_fingerprint',
    'request_fingerprint',
    'core_binding_digest',
    'registry_binding_digest',
    'tls_leaf_sha256',
    'bearer_sha256',
  };

  factory RequestKeyLeasePlan.parse(List<int> signing, List<int> possession) {
    if (signing.length > 4096 || possession.length > 4096) _denied();
    try {
      final text = ascii.decode(signing);
      final pop = ascii.decode(possession);
      if (!text.startsWith(_leaseDomain) ||
          !pop.startsWith(_possessionDomain)) {
        _denied();
      }
      final raw = text.substring(_leaseDomain.length);
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded.length != _keys.length ||
          !decoded.keys.every(_keys.contains) ||
          decoded['version'] is! int ||
          decoded['version'] != 1 ||
          decoded['actor_id'] != 'owner-local' ||
          decoded['generation'] is! int ||
          decoded['expires_at'] is! int ||
          !_digests.every((key) => _validHash(decoded[key])) ||
          decoded['enrollment_fingerprint'] == decoded['request_fingerprint']) {
        _denied();
      }
      final device = decoded['device_id'], session = decoded['session_id'];
      final generation = decoded['generation'] as int;
      final expiry = decoded['expires_at'] as int;
      final ids = decoded['read_chat_ids'];
      if (device is! String ||
          device.length != 20 ||
          !RegExp(r'^mdv_[A-Za-z0-9_-]{16}$').hasMatch(device) ||
          session is! String ||
          session.length != 20 ||
          !RegExp(r'^mss_[A-Za-z0-9_-]{16}$').hasMatch(session) ||
          generation < 1 ||
          generation >= 2147483648 ||
          expiry < 1 ||
          expiry > 253402300799 ||
          ids is! List ||
          ids.isEmpty ||
          ids.length > 50) {
        _denied();
      }
      var last = 0;
      final read = <int>[];
      for (final id in ids) {
        if (id is! int || !validPairingChatId(id) || id <= last) _denied();
        read.add(id);
        last = id;
      }
      final sorted = SplayTreeMap<String, Object>.from(decoded)
        ..['read_chat_ids'] = List<int>.unmodifiable(read);
      final canonical = jsonEncode(sorted);
      if (raw != canonical || pop != '$_possessionDomain$canonical') _denied();
      return RequestKeyLeasePlan._(Map.unmodifiable(sorted));
    } on FormatException {
      _denied();
    }
  }

  String get enrollmentFingerprint =>
      _fields['enrollment_fingerprint'] as String;
  String get requestFingerprint => _fields['request_fingerprint'] as String;
  int get expiresAt => _fields['expires_at'] as int;
  String get deviceId => _fields['device_id'] as String;
  int get generation => _fields['generation'] as int;
  String get coreBindingDigest => _fields['core_binding_digest'] as String;
  Set<int> get readChatIds =>
      Set.unmodifiable(_fields['read_chat_ids'] as List<int>);
  Uint8List get signingPayload =>
      Uint8List.fromList(ascii.encode('$_leaseDomain${jsonEncode(_fields)}'));
  Uint8List get possessionPayload => Uint8List.fromList(
    ascii.encode('$_possessionDomain${jsonEncode(_fields)}'),
  );
  String get digest => sha256.convert(signingPayload).toString();

  /// Compare with independent trusted context, never the challenge itself.
  /// Physical owner authorization and protected key lifecycle remain absent.
  void validate(
    RequestProofBinding binding,
    String expectedEnrollmentFingerprint,
    int nowUnix,
  ) {
    final expected = {
      'device_id': binding.deviceId,
      'session_id': binding.sessionId,
      'generation': binding.generation,
      'enrollment_fingerprint': expectedEnrollmentFingerprint,
      'request_fingerprint': binding.keyFingerprint,
      'core_binding_digest': binding.coreBindingDigest,
      'registry_binding_digest': binding.registryBindingDigest,
      'tls_leaf_sha256': binding.tlsLeafSha256,
      'bearer_sha256': binding.bearerSha256,
      'expires_at': binding.requestKeyExpiresAt,
    };
    if (expected.entries.any((e) => _fields[e.key] != e.value) ||
        readChatIds.length != binding.readChatIds.length ||
        !readChatIds.containsAll(binding.readChatIds) ||
        expiresAt <= nowUnix ||
        expiresAt - nowUnix > 300 ||
        expiresAt > binding.sessionExpiresAt) {
      _denied();
    }
  }
}
