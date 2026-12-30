import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Local lab only. No signing authority, owner proof, HTTP or execution.
enum ExactPlanFailureKind {
  encoding,
  shape,
  digest,
  scope,
  expired,
  stale,
  replay,
  mismatch,
  unavailable,
}

class ExactPlanFailure implements Exception {
  const ExactPlanFailure(this.kind);
  final ExactPlanFailureKind kind;
  @override
  String toString() => 'ExactPlanFailure(${kind.name})';
}

const exactPlanDomain = 'Assistessa/Familiar/ExactPlan/v1\u0000';
// Cross-platform safe integer range; never round a 64-bit Core ID on Web.
const exactPlanMaxSafeInt = 9007199254740991;
const exactPlanMaxTime = 253402300799;
final _hex = RegExp(r'^[a-f0-9]{64}$');
final _base64 = RegExp(r'^[A-Za-z0-9_-]+$');
final _nonPrintable = RegExp(r'[\p{C}\p{Z}]', unicode: true);

bool _identifier(String value, String prefix, int count) =>
    value.length == prefix.length + count &&
    value.startsWith(prefix) &&
    _base64.stringMatch(value.substring(prefix.length)) ==
        value.substring(prefix.length);
bool _digest(String value) => value.length == 64 && _hex.hasMatch(value);
bool _positive(int value) => value >= 1 && value <= exactPlanMaxSafeInt;
bool _validTime(int value) => value >= 1 && value <= exactPlanMaxTime;

String exactPlanBase64Url(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');
Uint8List decodeExactPlanBase64Url(String encoded, {required int maximum}) {
  if (encoded.isEmpty ||
      encoded.length > (maximum * 4 + 2) ~/ 3 ||
      _base64.stringMatch(encoded) != encoded ||
      encoded.length % 4 == 1) {
    throw const ExactPlanFailure(ExactPlanFailureKind.encoding);
  }
  try {
    final bytes = base64Url.decode(base64Url.normalize(encoded));
    if (bytes.length > maximum || exactPlanBase64Url(bytes) != encoded) {
      throw const ExactPlanFailure(ExactPlanFailureKind.encoding);
    }
    return bytes;
  } on FormatException {
    throw const ExactPlanFailure(ExactPlanFailureKind.encoding);
  }
}

/// Python json.dumps(sort_keys=True,separators=(',',':'),ensure_ascii=True)
/// for the exact flat strings/integers in this contract. Only used for
/// canonical equality checks and *synthetic fixture construction*, never
/// reconstructed signing bytes. No Unicode normalization.
String _quoted(String input) {
  final result = StringBuffer('"');
  for (final unit in input.codeUnits) {
    switch (unit) {
      case 0x22:
        result.write(r'\"');
      case 0x5c:
        result.write(r'\\');
      case 0x08:
        result.write(r'\b');
      case 0x09:
        result.write(r'\t');
      case 0x0a:
        result.write(r'\n');
      case 0x0c:
        result.write(r'\f');
      case 0x0d:
        result.write(r'\r');
      default:
        if (unit < 0x20 || unit >= 0x7f) {
          result.write(r'\u');
          result.write(unit.toRadixString(16).padLeft(4, '0'));
        } else {
          result.writeCharCode(unit);
        }
    }
  }
  result.write('"');
  return result.toString();
}

Uint8List encodeExactPlanCanonical(Map<String, Object> fields) {
  final keys = fields.keys.toList()..sort();
  final parts = <String>[];
  for (final key in keys) {
    final value = fields[key]!;
    if (value is! String && value is! int) {
      throw const ExactPlanFailure(ExactPlanFailureKind.shape);
    }
    parts.add('${_quoted(key)}:${value is String ? _quoted(value) : value}');
  }
  return Uint8List.fromList(ascii.encode('{${parts.join(',')}}'));
}

Map<String, dynamic> _parseCanonical(Uint8List bytes, Set<String> keys) {
  try {
    final raw = ascii.decode(bytes);
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> ||
        decoded.length != keys.length ||
        !decoded.keys.every(keys.contains) ||
        decoded.values.any((v) => v is! String && v is! int)) {
      throw const ExactPlanFailure(ExactPlanFailureKind.shape);
    }
    final canonical = encodeExactPlanCanonical(decoded.cast<String, Object>());
    // Duplicate keys, alternative escapes, order, whitespace, floating
    // numbers and lossy int conversion all fail exact byte comparison.
    if (ascii.decode(canonical) != raw) {
      throw const ExactPlanFailure(ExactPlanFailureKind.encoding);
    }
    return decoded;
  } on FormatException {
    throw const ExactPlanFailure(ExactPlanFailureKind.encoding);
  }
}

String _text(Map<String, dynamic> fields, String name) {
  final value = fields[name];
  if (value is! String) {
    throw const ExactPlanFailure(ExactPlanFailureKind.shape);
  }
  return value;
}

int _integer(Map<String, dynamic> fields, String name) {
  final value = fields[name];
  if (value is! int || !_positive(value)) {
    throw const ExactPlanFailure(ExactPlanFailureKind.shape);
  }
  return value;
}

bool _printable(String value) {
  if (value.isEmpty ||
      value.runes.length > 120 ||
      utf8.encode(value).length > 400) {
    return false;
  }
  // Python str.isprintable excludes categories C/Z except ASCII space.
  // Reject malformed UTF-16 (Dart rune iteration replaces lone surrogates).
  final units = value.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xd800 && unit <= 0xdbff) {
      if (++i >= units.length || units[i] < 0xdc00 || units[i] > 0xdfff) {
        return false;
      }
    } else if (unit >= 0xdc00 && unit <= 0xdfff) {
      return false;
    }
  }
  return !_nonPrintable.hasMatch(value.replaceAll(' ', ''));
}

const _planKeys = {
  'actor_id',
  'chat_id',
  'core_binding_digest',
  'device_id',
  'generation',
  'operation',
  'plan_id',
  'revision',
  'target',
  'value',
};
const _payloadKeys = {
  'actor_id',
  'capability',
  'challenge_id',
  'chat_id',
  'core_binding_sha256',
  'device_id',
  'expires_at',
  'generation',
  'grant_id',
  'key_fingerprint',
  'plan_sha256',
  'session_id',
};

class ExactPlan {
  const ExactPlan._({
    required this.actorId,
    required this.chatId,
    required this.coreBindingDigest,
    required this.deviceId,
    required this.generation,
    required this.operation,
    required this.planId,
    required this.revision,
    required this.target,
    required this.value,
  });
  final String actorId,
      coreBindingDigest,
      deviceId,
      operation,
      planId,
      target,
      value;
  final int chatId, generation, revision;
}

/// Independently supplied fixture session/begin expectation. Synthetic read
/// and action grant flags are not authenticated owner approval. No production
/// constructor/bridge is connected; local caller defaults to both denied.
class ExactPlanLabScope {
  const ExactPlanLabScope({
    required this.actorId,
    required this.deviceId,
    required this.generation,
    required this.chatId,
    required this.sessionId,
    required this.sessionExpiresAt,
    required this.grantId,
    required this.coreBindingDigest,
    required this.keyFingerprint,
    required this.planId,
    required this.revision,
    this.readGranted = false,
    this.actionGranted = false,
  });
  final String actorId,
      deviceId,
      sessionId,
      grantId,
      coreBindingDigest,
      keyFingerprint,
      planId;
  final int generation, chatId, sessionExpiresAt, revision;
  final bool readGranted, actionGranted;
}

class ExactPlanEnvelope {
  const ExactPlanEnvelope({
    required this.challengeId,
    required this.expiresAt,
    required this.planCanonicalBase64,
    required this.planDigest,
    required this.signingPayloadBase64,
    required this.payloadDigest,
  });
  final String challengeId,
      planCanonicalBase64,
      planDigest,
      signingPayloadBase64,
      payloadDigest;
  final int expiresAt;
}

class ExactPlanReview {
  ExactPlanReview._({
    required this.plan,
    required this.scope,
    required this.challengeId,
    required this.expiresAt,
    required this.planDigest,
    required this.payloadDigest,
    required Uint8List planBytes,
    required Uint8List payloadBytes,
  }) : _planBytes = Uint8List.fromList(planBytes),
       _payloadBytes = Uint8List.fromList(payloadBytes);
  final ExactPlan plan;
  final ExactPlanLabScope scope;
  final String challengeId, planDigest, payloadDigest;
  final int expiresAt;
  final Uint8List _planBytes, _payloadBytes;
  Uint8List get planBytes => Uint8List.fromList(_planBytes);
  Uint8List get signingPayload => Uint8List.fromList(_payloadBytes);
  String get canonicalPlanText => ascii.decode(_planBytes);
  String get contextKey =>
      '${plan.planId}/${plan.revision}/${scope.sessionId}/${scope.grantId}';
}

/// Validates exact server-shaped bytes against independent lab scope and time.
/// It does NOT prove owner identity, verify a device signature, authorize an
/// action, or return an execution receipt. Verification of the expired public
/// vector happens only in test code using established dev-only crypto.
ExactPlanReview parseExactPlanReview(
  ExactPlanEnvelope envelope,
  ExactPlanLabScope scope, {
  required int nowUnix,
}) {
  if (!scope.readGranted ||
      !scope.actionGranted ||
      scope.actorId != 'owner-local' ||
      !_identifier(scope.deviceId, 'mdv_', 16) ||
      !_identifier(scope.sessionId, 'mss_', 16) ||
      !_identifier(scope.grantId, 'mag_', 22) ||
      !_identifier(scope.planId, 'mpl_', 22) ||
      !_positive(scope.chatId) ||
      !_positive(scope.revision) ||
      scope.generation < 1 ||
      scope.generation >= 2147483648 ||
      !_digest(scope.coreBindingDigest) ||
      !_digest(scope.keyFingerprint)) {
    throw const ExactPlanFailure(ExactPlanFailureKind.scope);
  }
  if (!_validTime(nowUnix) ||
      !_validTime(scope.sessionExpiresAt) ||
      !_validTime(envelope.expiresAt) ||
      envelope.expiresAt <= nowUnix ||
      scope.sessionExpiresAt <= nowUnix) {
    throw const ExactPlanFailure(ExactPlanFailureKind.expired);
  }
  if (envelope.expiresAt > scope.sessionExpiresAt ||
      envelope.expiresAt - nowUnix > 90) {
    throw const ExactPlanFailure(ExactPlanFailureKind.scope);
  }
  if (!_identifier(envelope.challengeId, 'mac_', 43) ||
      !_digest(envelope.planDigest) ||
      !_digest(envelope.payloadDigest)) {
    throw const ExactPlanFailure(ExactPlanFailureKind.shape);
  }
  final planBytes = decodeExactPlanBase64Url(
    envelope.planCanonicalBase64,
    maximum: 2048,
  );
  final payloadBytes = decodeExactPlanBase64Url(
    envelope.signingPayloadBase64,
    maximum: 2048,
  );
  if (sha256.convert(planBytes).toString() != envelope.planDigest ||
      sha256.convert(payloadBytes).toString() != envelope.payloadDigest) {
    throw const ExactPlanFailure(ExactPlanFailureKind.digest);
  }
  final planMap = _parseCanonical(planBytes, _planKeys);
  final plan = ExactPlan._(
    actorId: _text(planMap, 'actor_id'),
    chatId: _integer(planMap, 'chat_id'),
    coreBindingDigest: _text(planMap, 'core_binding_digest'),
    deviceId: _text(planMap, 'device_id'),
    generation: _integer(planMap, 'generation'),
    operation: _text(planMap, 'operation'),
    planId: _text(planMap, 'plan_id'),
    revision: _integer(planMap, 'revision'),
    target: _text(planMap, 'target'),
    value: _text(planMap, 'value'),
  );
  if (plan.operation != 'fixture.record' ||
      !_identifier(plan.target, 'fixture_', plan.target.length - 8) ||
      plan.target.length < 9 ||
      plan.target.length > 56 ||
      !_printable(plan.value)) {
    throw const ExactPlanFailure(ExactPlanFailureKind.shape);
  }
  if (plan.actorId != scope.actorId ||
      plan.deviceId != scope.deviceId ||
      plan.chatId != scope.chatId ||
      plan.generation != scope.generation ||
      plan.coreBindingDigest != scope.coreBindingDigest ||
      plan.planId != scope.planId) {
    throw const ExactPlanFailure(ExactPlanFailureKind.scope);
  }
  if (plan.revision != scope.revision) {
    throw const ExactPlanFailure(ExactPlanFailureKind.stale);
  }
  final prefix = ascii.encode(exactPlanDomain);
  if (payloadBytes.length <= prefix.length ||
      !prefix.asMap().entries.every(
        (entry) => payloadBytes[entry.key] == entry.value,
      )) {
    throw const ExactPlanFailure(ExactPlanFailureKind.encoding);
  }
  final payloadMap = _parseCanonical(
    Uint8List.sublistView(payloadBytes, prefix.length),
    _payloadKeys,
  );
  final expected = <String, Object>{
    'actor_id': scope.actorId,
    'capability': 'action.authorize',
    'challenge_id': envelope.challengeId,
    'chat_id': scope.chatId,
    'core_binding_sha256': scope.coreBindingDigest,
    'device_id': scope.deviceId,
    'expires_at': envelope.expiresAt,
    'generation': scope.generation,
    'grant_id': scope.grantId,
    'key_fingerprint': scope.keyFingerprint,
    'plan_sha256': envelope.planDigest,
    'session_id': scope.sessionId,
  };
  if (expected.entries.any((entry) => payloadMap[entry.key] != entry.value)) {
    throw const ExactPlanFailure(ExactPlanFailureKind.scope);
  }
  return ExactPlanReview._(
    plan: plan,
    scope: scope,
    challengeId: envelope.challengeId,
    expiresAt: envelope.expiresAt,
    planDigest: envelope.planDigest,
    payloadDigest: envelope.payloadDigest,
    planBytes: planBytes,
    payloadBytes: payloadBytes,
  );
}
