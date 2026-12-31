import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../domain/mobile_pairing.dart';
import 'request_key_lease_codec.dart';
import 'request_proof_codec.dart';

/// Private platform contract only. Neither shipping platform implements this
/// channel, and the default authorization denies before any invocation. A
/// mock response cannot establish native hardware or owner authority.
final class NativeRequestKeyLeaseBridge implements RequestProofLabSigner {
  NativeRequestKeyLeaseBridge({
    required this.currentBinding,
    Future<bool> Function(RequestKeyLeasePlan)? approve,
    DateTime Function()? clock,
    this._channel = const MethodChannel(
      'tech.restoreinternet.familiar/request_key_lease_v1',
    ),
  }) : _approve = approve ?? _deny,
       _clock = clock ?? DateTime.now;

  final RequestProofBinding? Function() currentBinding;
  final Future<bool> Function(RequestKeyLeasePlan) _approve;
  final DateTime Function() _clock;
  final MethodChannel _channel;
  final _nonces = <String>{};
  RequestProofBinding? _binding;
  Uint8List? _public;
  String? _operation;
  Timer? _timer;
  Future<bool>? _cleanup;
  bool _claimed = false, _closed = false, _busy = false;

  static Future<bool> _deny(RequestKeyLeasePlan _) async => false;
  int get _now => _clock().millisecondsSinceEpoch ~/ 1000;
  bool get isOpen =>
      !_closed &&
      _public != null &&
      identical(currentBinding(), _binding) &&
      _binding!.authorizationExpiresAt > _now;

  /// Bind only a lease already committed by an independently trusted native
  /// owner/transport boundary. The platform must verify that proof itself;
  /// these arguments and Dart approval alone are NOT evidence of it. There is
  /// deliberately no create/import key, bearer, or activate lease method here.
  Future<void> bindApprovedLease({
    required RequestKeyLeasePlan plan,
    required String enrollmentFingerprint,
  }) async {
    if (_closed) _disposed();
    if (_claimed) throw const PairingFailure(PairingFailureKind.conflict);
    _claimed = true;
    try {
      final binding = currentBinding();
      if (binding == null || binding.requestKeyExpiresAt == null) _forbidden();
      plan.validate(binding, enrollmentFingerprint, _now);
      _binding = binding;
      if (!await _approve(plan)) _forbidden();
      _checkBinding();
      plan.validate(binding, enrollmentFingerprint, _now);
      final random = Random.secure();
      final operation = List.generate(
        16,
        (_) => random.nextInt(256),
      ).map((n) => n.toRadixString(16).padLeft(2, '0')).join();
      _operation = operation;
      _timer = Timer(
        DateTime.fromMillisecondsSinceEpoch(
          binding.authorizationExpiresAt * 1000,
          isUtc: true,
        ).difference(_clock()),
        close,
      );
      final result = await _call('bindApprovedLease', {
        'operation_id': operation,
        'lease_payload': plan.signingPayload,
        'possession_payload': plan.possessionPayload,
        'plan_sha256': plan.digest,
        'session_expires_at': binding.sessionExpiresAt,
      });
      _checkBinding();
      final public = result['public_spki_der'];
      if (!_keys(result, {
            'operation_id',
            'plan_sha256',
            'public_spki_der',
            'expires_at',
          }) ||
          result['operation_id'] != operation ||
          result['plan_sha256'] != plan.digest ||
          result['expires_at'] != binding.authorizationExpiresAt ||
          result['expires_at'] is! int ||
          public is! Uint8List ||
          !_spki(public) ||
          sha256.convert(public).toString() != binding.keyFingerprint) {
        throw const PairingFailure(PairingFailureKind.keyMismatch);
      }
      _public = Uint8List.fromList(public);
    } on PairingFailure {
      close();
      rethrow;
    } catch (_) {
      close();
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
    }
  }

  @override
  Future<Uint8List> publicKeySpkiDer() async {
    _checkOpen();
    return Uint8List.fromList(_public!);
  }

  @override
  Future<Uint8List> signRequestP256Sha256Der(Uint8List exactPayload) async {
    _checkOpen();
    if (_busy) throw const PairingFailure(PairingFailureKind.busy);
    _busy = true;
    try {
      const domain = 'Assistessa/Familiar/RequestProof/v1\u0000';
      if (exactPayload.length > 4096) _forbidden();
      final bytes = Uint8List.fromList(exactPayload);
      final text = ascii.decode(bytes);
      if (!text.startsWith(domain)) _forbidden();
      final raw = jsonDecode(text.substring(domain.length));
      if (raw is! Map || raw['method'] is! String || raw['route'] is! String) {
        _forbidden();
      }
      final challenge = RequestProofChallenge.parse(raw);
      final canonical = challenge.canonicalPayload;
      if (ascii.decode(canonical) != text) _forbidden();
      final intent = RequestProofIntent(raw['method'], raw['route'], const []);
      challenge.validate(intent, _binding!, _now);
      if (_nonces.length >= 128) {
        throw const PairingFailure(PairingFailureKind.rateLimited);
      }
      if (!_nonces.add(challenge.nonce)) {
        throw const PairingFailure(PairingFailureKind.conflict);
      }
      final result = await _call('signRequest', {
        'operation_id': _operation,
        'request_payload': canonical,
      });
      _checkOpen();
      challenge.validate(intent, _binding!, _now);
      final sig = result['signature_der'];
      if (!_keys(result, {'operation_id', 'nonce', 'signature_der'}) ||
          result['operation_id'] != _operation ||
          result['nonce'] != challenge.nonce ||
          sig is! Uint8List ||
          !_signature(sig)) {
        throw const PairingFailure(PairingFailureKind.invalidSignature);
      }
      return Uint8List.fromList(sig);
    } on PairingFailure {
      close();
      rethrow;
    } catch (_) {
      close();
      _forbidden();
    } finally {
      _busy = false;
    }
  }

  /// Synchronous local denial. This does not claim remote revoke or native
  /// deletion. Native invalidation MUST tombstone the operation even during
  /// a pending bind/sign; subsequent operations cannot recreate that key.
  void close() {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    _timer = null;
    _binding = null;
    _public = null;
    final operation = _operation;
    if (operation != null) _cleanup = _invalidate(operation);
  }

  /// Explicit native cleanup acknowledgement, never server revocation.
  Future<bool> get cleanupConfirmed => _cleanup ?? Future.value(false);

  Future<bool> _invalidate(String operation) async {
    try {
      final result = await _call('invalidate', {'operation_id': operation});
      return _keys(result, {'operation_id', 'invalidated'}) &&
          result['operation_id'] == operation &&
          result['invalidated'] == true;
    } catch (_) {
      return false;
    }
  }

  void _checkBinding() {
    if (_closed) _disposed();
    final binding = _binding;
    if (binding == null ||
        !identical(currentBinding(), binding) ||
        binding.authorizationExpiresAt <= _now) {
      close();
      _forbidden();
    }
  }

  void _checkOpen() {
    _checkBinding();
    if (_public == null) _forbidden();
  }

  Future<Map<Object?, Object?>> _call(
    String method,
    Map<String, Object?> args,
  ) async {
    try {
      final result = await _channel
          .invokeMapMethod<Object?, Object?>(method, args)
          .timeout(const Duration(seconds: 15));
      if (result == null) {
        throw const PairingFailure(PairingFailureKind.protocol);
      }
      return result;
    } on PairingFailure {
      rethrow;
    } on PlatformException catch (error) {
      throw PairingFailure(switch (error.code) {
        'cancelled' || 'denied' => PairingFailureKind.forbidden,
        'busy' => PairingFailureKind.busy,
        'invalidated' => PairingFailureKind.disposed,
        'mismatch' => PairingFailureKind.keyMismatch,
        _ => PairingFailureKind.keyUnavailable,
      });
    } catch (_) {
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
    }
  }

  static bool _keys(Map<Object?, Object?> map, Set<String> keys) =>
      map.length == keys.length && map.keys.every(keys.contains);
  static bool _spki(Uint8List der) {
    const header = [
      0x30,
      0x59,
      0x30,
      0x13,
      0x06,
      0x07,
      0x2a,
      0x86,
      0x48,
      0xce,
      0x3d,
      0x02,
      0x01,
      0x06,
      0x08,
      0x2a,
      0x86,
      0x48,
      0xce,
      0x3d,
      0x03,
      0x01,
      0x07,
      0x03,
      0x42,
      0x00,
      0x04,
    ];
    return der.length == 91 &&
        header.asMap().entries.every((e) => der[e.key] == e.value);
  }

  static bool _signature(Uint8List der) {
    if (der.length < 8 ||
        der.length > 72 ||
        der.first != 0x30 ||
        der[1] != der.length - 2) {
      return false;
    }
    var offset = 2;
    for (var i = 0; i < 2; i++) {
      if (offset + 2 >= der.length || der[offset++] != 0x02) return false;
      final size = der[offset++];
      if (size < 1 || size > 33 || offset + size > der.length) return false;
      if ((der[offset] & 0x80) != 0 ||
          (der[offset] == 0 && (size == 1 || (der[offset + 1] & 0x80) == 0)) ||
          (size == 33 && der[offset] != 0)) {
        return false;
      }
      offset += size;
    }
    return offset == der.length;
  }
}

Never _forbidden() => throw const PairingFailure(PairingFailureKind.forbidden);
Never _disposed() => throw const PairingFailure(PairingFailureKind.disposed);
