import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../domain/mobile_pairing.dart';
import 'pairing_proof.dart';

const _emptyBody =
    'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
const _domain = 'Assistessa/Familiar/RequestProof/v1\u0000';
final _hash = RegExp(r'^[a-f0-9]{64}$');
final _device = RegExp(r'^mdv_[A-Za-z0-9_-]{16}$');
final _session = RegExp(r'^mss_[A-Za-z0-9_-]{16}$');
final _chatRoute = RegExp(r'^/v1/mobile/chats/([1-9][0-9]{0,18})/messages$');

bool _matches(RegExp pattern, String value) =>
    pattern.firstMatch(value)?.group(0) == value;
Never _invalid() =>
    throw const PairingFailure(PairingFailureKind.invalidRequest);

/// Only exact proposed request targets, never a normalized URI.
final class RequestProofIntent {
  const RequestProofIntent._(this.method, this.route, this.chatId);
  factory RequestProofIntent(String method, String route, List<int> body) {
    if (body.isNotEmpty) _invalid();
    if ((method == 'GET' && route == '/v1/mobile/session') ||
        (method == 'POST' && route == '/v1/mobile/session/revoke')) {
      return RequestProofIntent._(method, route, null);
    }
    final match = _chatRoute.firstMatch(route);
    if (method != 'GET' || match?.group(0) != route) _invalid();
    final id = int.tryParse(match!.group(1)!);
    // Client intentionally supports only safely representable chat IDs.
    if (id == null || !validPairingChatId(id)) _invalid();
    return RequestProofIntent._(method, route, id);
  }
  final String method, route;
  final int? chatId;
}

/// Independent current identity, supplied by a future trusted local
/// enrollment/transport boundary; never reconstructed from a challenge.
/// Retains token hash only, derived from the current volatile bearer.
final class RequestProofBinding {
  RequestProofBinding({
    required this.deviceId,
    required this.sessionId,
    required this.generation,
    required this.keyFingerprint,
    required this.coreBindingDigest,
    required this.registryBindingDigest,
    required this.tlsLeafSha256,
    required this.bearerSha256,
    required this.sessionExpiresAt,
    this.requestKeyExpiresAt,
    required Set<int> readChatIds,
  }) : readChatIds = Set.unmodifiable(readChatIds) {
    final leaseExpiry = requestKeyExpiresAt;
    if (!_matches(_device, deviceId) ||
        !_matches(_session, sessionId) ||
        generation < 1 ||
        generation >= 2147483648 ||
        sessionExpiresAt < 1 ||
        sessionExpiresAt > 253402300799 ||
        (leaseExpiry != null &&
            (leaseExpiry < 1 || leaseExpiry > sessionExpiresAt)) ||
        ![
          keyFingerprint,
          coreBindingDigest,
          registryBindingDigest,
          tlsLeafSha256,
          bearerSha256,
        ].every((v) => _matches(_hash, v)) ||
        !readChatIds.every(validPairingChatId)) {
      _invalid();
    }
  }
  final String deviceId,
      sessionId,
      keyFingerprint,
      coreBindingDigest,
      registryBindingDigest,
      tlsLeafSha256,
      bearerSha256;
  final int generation, sessionExpiresAt;

  /// Independently approved delegated-key lease expiry, distinct from the
  /// original session expiry. Null only for the existing enrolled-key lab.
  final int? requestKeyExpiresAt;
  int get authorizationExpiresAt => requestKeyExpiresAt ?? sessionExpiresAt;
  final Set<int> readChatIds;

  static String hashVolatileBearer(String bearer) {
    if (!validPairingToken(bearer, 'asm2s_')) _invalid();
    return sha256.convert(ascii.encode(bearer)).toString();
  }
}

/// Strict decoded-map canonicalization. Eventual HTTP decoder must independently
/// reject duplicate JSON keys before passing it here. No transport exists now.
final class RequestProofChallenge {
  RequestProofChallenge._(this._fields);
  static const _keys = {
    'version',
    'nonce',
    'method',
    'route',
    'body_sha256',
    'actor_id',
    'device_id',
    'session_id',
    'generation',
    'key_fingerprint',
    'core_binding_digest',
    'registry_binding_digest',
    'tls_leaf_sha256',
    'bearer_sha256',
    'expires_at',
  };
  static const _digests = {
    'nonce',
    'body_sha256',
    'key_fingerprint',
    'core_binding_digest',
    'registry_binding_digest',
    'tls_leaf_sha256',
    'bearer_sha256',
  };

  factory RequestProofChallenge.parse(Map<Object?, Object?> fields) {
    if (fields.length != _keys.length ||
        !fields.keys.every(_keys.contains) ||
        fields['version'] is! int ||
        fields['version'] != 1 ||
        fields['generation'] is! int ||
        fields['expires_at'] is! int ||
        fields['actor_id'] != 'owner-local') {
      _invalid();
    }
    final generation = fields['generation'] as int;
    final expires = fields['expires_at'] as int;
    if (generation < 1 ||
        generation >= 2147483648 ||
        expires < 1 ||
        expires > 253402300799) {
      _invalid();
    }
    for (final name in _digests) {
      final value = fields[name];
      if (value is! String || !_matches(_hash, value)) _invalid();
    }
    final device = fields['device_id'], session = fields['session_id'];
    final method = fields['method'], route = fields['route'];
    if (device is! String ||
        !_matches(_device, device) ||
        session is! String ||
        !_matches(_session, session) ||
        method is! String ||
        route is! String ||
        fields['body_sha256'] != _emptyBody) {
      _invalid();
    }
    RequestProofIntent(method, route, const []);
    return RequestProofChallenge._(
      Map.unmodifiable(SplayTreeMap<String, Object>.from(fields)),
    );
  }

  final Map<String, Object> _fields;
  String get nonce => _fields['nonce'] as String;
  int get expiresAt => _fields['expires_at'] as int;
  Uint8List get canonicalPayload =>
      Uint8List.fromList(ascii.encode('$_domain${jsonEncode(_fields)}'));

  void validate(
    RequestProofIntent intent,
    RequestProofBinding binding,
    int now,
  ) {
    if (expiresAt <= now ||
        expiresAt - now > 30 ||
        expiresAt > binding.authorizationExpiresAt ||
        binding.authorizationExpiresAt <= now) {
      throw const PairingFailure(PairingFailureKind.expiredEnrollment);
    }
    final expected = {
      'method': intent.method,
      'route': intent.route,
      'device_id': binding.deviceId,
      'session_id': binding.sessionId,
      'generation': binding.generation,
      'key_fingerprint': binding.keyFingerprint,
      'core_binding_digest': binding.coreBindingDigest,
      'registry_binding_digest': binding.registryBindingDigest,
      'tls_leaf_sha256': binding.tlsLeafSha256,
      'bearer_sha256': binding.bearerSha256,
    };
    if (expected.entries.any((e) => _fields[e.key] != e.value) ||
        (intent.chatId != null &&
            !binding.readChatIds.contains(intent.chatId))) {
      throw const PairingFailure(PairingFailureKind.forbidden);
    }
  }
}

/// Separate request-purpose seam: deliberately not DeviceKeySigner; existing
/// Pairing/v1 hardware bridge remains domain-constrained and disabled.
abstract interface class RequestProofLabSigner {
  Future<Uint8List> publicKeySpkiDer();
  Future<Uint8List> signRequestP256Sha256Der(Uint8List exactPayload);
}

class UnavailableRequestProofLabSigner implements RequestProofLabSigner {
  const UnavailableRequestProofLabSigner();
  @override
  Future<Uint8List> publicKeySpkiDer() async =>
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
  @override
  Future<Uint8List> signRequestP256Sha256Der(Uint8List exactPayload) async =>
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
}

Future<bool> _denyRequestProof(RequestProofIntent _) async => false;

/// Internal lab only, no HTTP integration. Each nonce gets at most one local
/// attempt, including denial/failure. Exhausted budget or changed binding denies.
/// An accepted signature isn't authorization: Core must independently consume it.
final class RequestProofLabGate {
  RequestProofLabGate({
    required this.currentBinding,
    required this.nowUnix,
    this.signer = const UnavailableRequestProofLabSigner(),
    this.approve = _denyRequestProof,
  });
  final RequestProofBinding? Function() currentBinding;
  final int Function() nowUnix;
  final RequestProofLabSigner signer;
  final Future<bool> Function(RequestProofIntent) approve;
  final Set<String> _used = {};
  RequestProofBinding? _fixedBinding;
  bool _closed = false, _busy = false;
  void close() => _closed = true;

  Future<String> sign(
    RequestProofChallenge challenge,
    RequestProofIntent intent,
  ) async {
    if (_closed) throw const PairingFailure(PairingFailureKind.disposed);
    if (_busy) throw const PairingFailure(PairingFailureKind.busy);
    final binding = currentBinding();
    if (binding == null) {
      throw const PairingFailure(PairingFailureKind.forbidden);
    }
    challenge.validate(intent, binding, nowUnix());
    if (_fixedBinding != null && !identical(_fixedBinding, binding)) {
      throw const PairingFailure(PairingFailureKind.staleGeneration);
    }
    _fixedBinding = binding;
    if (_used.contains(challenge.nonce)) {
      throw const PairingFailure(PairingFailureKind.conflict);
    }
    if (_used.length >= 128) {
      throw const PairingFailure(PairingFailureKind.rateLimited);
    }
    _used.add(challenge.nonce);
    _busy = true;
    void recheck() {
      if (_closed) throw const PairingFailure(PairingFailureKind.disposed);
      // A trusted owner replaces this immutable binding on any authority change.
      if (!identical(currentBinding(), binding)) {
        throw const PairingFailure(PairingFailureKind.staleGeneration);
      }
      challenge.validate(intent, binding, nowUnix());
    }

    try {
      if (!await approve(intent)) {
        throw const PairingFailure(PairingFailureKind.forbidden);
      }
      recheck();
      final public = await signer.publicKeySpkiDer();
      recheck();
      if (public.length != 91 ||
          sha256.convert(public).toString() != binding.keyFingerprint) {
        throw const PairingFailure(PairingFailureKind.keyMismatch);
      }
      final signature = Uint8List.fromList(
        await signer.signRequestP256Sha256Der(challenge.canonicalPayload),
      );
      recheck();
      // Wire framing only; native signer and Core own full DER/curve validation.
      if (signature.length < 8 ||
          signature.length > 72 ||
          signature.first != 0x30 ||
          signature[1] != signature.length - 2) {
        throw const PairingFailure(PairingFailureKind.invalidSignature);
      }
      return pairingBase64Url(signature);
    } on PairingFailure {
      rethrow;
    } catch (_) {
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
    } finally {
      _busy = false;
    }
  }
}
