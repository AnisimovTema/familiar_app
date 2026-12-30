import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import '../domain/mobile_pairing.dart';

final _hex = RegExp(r'^[a-f0-9]{64}$');
final _base64url = RegExp(r'^[A-Za-z0-9_-]+$');
final _device = RegExp(r'^mdv_[A-Za-z0-9_-]{16}$');
const _domain = 'Assistessa/Familiar/Pairing/v1\u0000';
const maxPairingChatId = 9007199254740991;

String pairingBase64Url(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');
Uint8List decodePairingBase64Url(String value) {
  if (!_base64url.hasMatch(value) || value.length % 4 == 1) {
    throw const PairingFailure(PairingFailureKind.invalidEnrollment);
  }
  try {
    final bytes = base64Url.decode(base64Url.normalize(value));
    if (pairingBase64Url(bytes) != value) {
      throw const PairingFailure(PairingFailureKind.invalidEnrollment);
    }
    return bytes;
  } on FormatException {
    throw const PairingFailure(PairingFailureKind.invalidEnrollment);
  }
}

bool validPairingToken(String value, String prefix) {
  if (!value.startsWith(prefix) || value.length != prefix.length + 43) {
    return false;
  }
  try {
    return decodePairingBase64Url(value.substring(prefix.length)).length == 32;
  } on PairingFailure {
    return false;
  }
}

bool validPairingChatId(int id) => id > 0 && id <= maxPairingChatId;

/// Verify the exact owner fixture envelope against approved identity/grants.
/// JSON is parsed and canonical equality checked only to reject ambiguity; the
/// bytes passed to the signer are ALWAYS the original out-of-band bytes.
void validatePairingEnvelope(
  PairingEnrollment enrollment,
  Uri expectedOrigin,
  String expectedCaSha256,
  DateTime now,
) {
  if (enrollment.approvedOrigin != expectedOrigin ||
      enrollment.approvedCaSha256 != expectedCaSha256 ||
      !_hex.hasMatch(expectedCaSha256)) {
    throw const PairingFailure(PairingFailureKind.originMismatch);
  }
  final expires = enrollment.expiresAtUnix;
  if (expires < 1 ||
      expires > 253402300799 ||
      enrollment.generation < 1 ||
      enrollment.generation >= 2147483648 ||
      !_device.hasMatch(enrollment.deviceId) ||
      !_hex.hasMatch(enrollment.keyFingerprint) ||
      !_hex.hasMatch(enrollment.coreBindingDigest) ||
      !validPairingToken(enrollment.bearer, 'asm2e_')) {
    throw const PairingFailure(PairingFailureKind.invalidEnrollment);
  }
  final remaining = DateTime.fromMillisecondsSinceEpoch(
    expires * 1000,
    isUtc: true,
  ).difference(now);
  if (remaining <= Duration.zero) {
    throw const PairingFailure(PairingFailureKind.expiredEnrollment);
  }
  if (remaining > const Duration(seconds: 310)) {
    throw const PairingFailure(PairingFailureKind.invalidEnrollment);
  }
  final read = enrollment.readChatIds.toSet(),
      converse = enrollment.converseChatIds.toSet();
  if (read.isEmpty ||
      read.length > 50 ||
      read.length != enrollment.readChatIds.length ||
      converse.length != enrollment.converseChatIds.length ||
      !read.every(validPairingChatId) ||
      !read.containsAll(converse)) {
    throw const PairingFailure(PairingFailureKind.invalidEnrollment);
  }
  final payload = enrollment.signingPayload;
  if (payload.isEmpty || payload.length > 2048) {
    throw const PairingFailure(PairingFailureKind.invalidEnrollment);
  }
  try {
    final text = ascii.decode(payload);
    if (!text.startsWith(_domain)) {
      throw const PairingFailure(PairingFailureKind.invalidEnrollment);
    }
    final raw = text.substring(_domain.length);
    final decoded = jsonDecode(raw);
    final grants = sha256
        .convert(
          ascii.encode(
            jsonEncode({
              'converse': converse.toList()..sort(),
              'read': read.toList()..sort(),
            }),
          ),
        )
        .toString();
    // Field order matches Core sorted-key ASCII JSON. Compare, never sign
    // this re-encoding; it also rejects extra fields or duplicate keys.
    final expected = {
      'actor_id': 'owner-local',
      'core_binding_sha256': enrollment.coreBindingDigest,
      'credential_sha256': sha256
          .convert(ascii.encode(enrollment.bearer))
          .toString(),
      'device_id': enrollment.deviceId,
      'expires_at': enrollment.expiresAtUnix,
      'generation': enrollment.generation,
      'grants_sha256': grants,
      'key_fingerprint': enrollment.keyFingerprint,
    };
    if (decoded is! Map<String, dynamic> ||
        decoded.length != expected.length ||
        decoded['generation'] is! int ||
        decoded['expires_at'] is! int ||
        expected.entries.any((entry) => decoded[entry.key] != entry.value) ||
        raw != jsonEncode(expected)) {
      throw const PairingFailure(PairingFailureKind.invalidEnrollment);
    }
  } on FormatException {
    throw const PairingFailure(PairingFailureKind.invalidEnrollment);
  }
}

/// Produce the header from a trusted native/test signer. This validates only
/// wire bounds and the approved public-key fingerprint; canonical DER ECDSA
/// is the signer's responsibility and server verifies the cryptography.
Future<String> makePairingProof(
  PairingEnrollment enrollment,
  DeviceKeySigner signer,
) async {
  final Uint8List publicKey;
  try {
    publicKey = Uint8List.fromList(await signer.publicKeySpkiDer());
  } on PairingFailure {
    rethrow;
  } catch (_) {
    throw const PairingFailure(PairingFailureKind.keyUnavailable);
  }
  if (publicKey.isEmpty ||
      publicKey.length > 512 ||
      sha256.convert(publicKey).toString() != enrollment.keyFingerprint) {
    throw const PairingFailure(PairingFailureKind.keyMismatch);
  }
  final Uint8List signature;
  try {
    signature = Uint8List.fromList(
      await signer.signP256Sha256Der(enrollment.signingPayload),
    );
  } on PairingFailure {
    rethrow;
  } catch (_) {
    throw const PairingFailure(PairingFailureKind.keyUnavailable);
  }
  // P-256 DER sequence length is short-form and at most 72 bytes. Full DER
  // integer canonicality and ECDSA verification belong to established signer/
  // Core library, never a bespoke client cryptographic implementation.
  if (signature.length < 8 ||
      signature.length > 72 ||
      signature.first != 0x30 ||
      signature[1] != signature.length - 2) {
    throw const PairingFailure(PairingFailureKind.invalidSignature);
  }
  final proof = pairingBase64Url(signature);
  if (proof.length > 96) {
    throw const PairingFailure(PairingFailureKind.invalidSignature);
  }
  return proof;
}
