import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../domain/mobile_pairing.dart';

enum NativeKeyOperation { create, publicKey, sign, delete }

/// This is only an application-side consent seam. Platform permissions and
/// biometric authorization are independent, and the native lab remains off.
class NativeKeyRequest {
  const NativeKeyRequest(
    this.operation,
    this.alias, {
    this.expectedFingerprint,
    this.payloadSha256,
  });
  final NativeKeyOperation operation;
  final String alias;
  final String? expectedFingerprint, payloadSha256;
}

typedef NativeKeyAuthorization =
    Future<bool> Function(NativeKeyRequest request);

Future<bool> _deny(NativeKeyRequest _) async => false;

class NativePublicKey {
  NativePublicKey._(this.alias, Uint8List der) : _der = Uint8List.fromList(der);
  final String alias;
  final Uint8List _der;
  Uint8List get spkiDer => Uint8List.fromList(_der);
  String get fingerprint => sha256.convert(_der).toString();
}

/// No key is created when constructing this object or binding a signer.
/// No OS implementation is enabled by default, and there is no software
/// fallback. A future reviewed owner UI must independently authorize every
/// request; an app PIN alone is not consent or OS biometric authorization.
class NativePairingKeyBridge {
  NativePairingKeyBridge({
    MethodChannel channel = const MethodChannel(
      'tech.restoreinternet.familiar/pairing_key_v1',
    ),
    NativeKeyAuthorization authorize = _deny,
  }) : _channel = channel,
       _authorize = authorize;

  final MethodChannel _channel;
  final NativeKeyAuthorization _authorize;
  bool _busy = false;
  static final _alias = RegExp(r'^familiar\.pairing\.v1\.[a-f0-9]{32}$');
  static final _hash = RegExp(r'^[a-f0-9]{64}$');
  static final _prefix = ascii.encode('Assistessa/Familiar/Pairing/v1\u0000');

  static void _validate(String alias, [String? fingerprint]) {
    if (alias.length != 52 ||
        !_alias.hasMatch(alias) ||
        (fingerprint != null &&
            (fingerprint.length != 64 || !_hash.hasMatch(fingerprint)))) {
      throw const PairingFailure(PairingFailureKind.invalidRequest);
    }
  }

  Future<NativePublicKey> create(String alias) async {
    _validate(alias);
    final raw = await _call(NativeKeyRequest(NativeKeyOperation.create, alias));
    return _publicKey(alias, raw, const {'alias', 'public_spki_der'});
  }

  DeviceKeySigner bind({
    required String alias,
    required String expectedFingerprint,
  }) {
    _validate(alias, expectedFingerprint);
    return _BoundNativeSigner(this, alias, expectedFingerprint);
  }

  Future<void> delete({
    required String alias,
    required String expectedFingerprint,
  }) async {
    _validate(alias, expectedFingerprint);
    final raw = await _call(
      NativeKeyRequest(
        NativeKeyOperation.delete,
        alias,
        expectedFingerprint: expectedFingerprint,
      ),
    );
    if (!_keys(raw, {'alias', 'deleted'}) ||
        raw['alias'] != alias ||
        raw['deleted'] != true) {
      throw const PairingFailure(PairingFailureKind.protocol);
    }
  }

  Future<NativePublicKey> _read(String alias, String fingerprint) async {
    final raw = await _call(
      NativeKeyRequest(
        NativeKeyOperation.publicKey,
        alias,
        expectedFingerprint: fingerprint,
      ),
    );
    final key = _publicKey(alias, raw, const {'alias', 'public_spki_der'});
    _checkFingerprint(key, fingerprint);
    return key;
  }

  Future<Uint8List> _sign(
    String alias,
    String fingerprint,
    Uint8List provided,
  ) async {
    final payload = Uint8List.fromList(provided);
    if (payload.length <= _prefix.length ||
        payload.length > 2048 ||
        !_prefix.asMap().entries.every(
          (entry) => payload[entry.key] == entry.value,
        )) {
      throw const PairingFailure(PairingFailureKind.invalidRequest);
    }
    final raw = await _call(
      NativeKeyRequest(
        NativeKeyOperation.sign,
        alias,
        expectedFingerprint: fingerprint,
        payloadSha256: sha256.convert(payload).toString(),
      ),
      payload: payload,
    );
    final key = _publicKey(alias, raw, const {
      'alias',
      'public_spki_der',
      'signature_der',
    });
    _checkFingerprint(key, fingerprint);
    final signature = raw['signature_der'];
    if (signature is! Uint8List || !_validSignatureDer(signature)) {
      throw const PairingFailure(PairingFailureKind.invalidSignature);
    }
    return Uint8List.fromList(signature);
  }

  Future<Map<Object?, Object?>> _call(
    NativeKeyRequest request, {
    Uint8List? payload,
  }) async {
    if (_busy) throw const PairingFailure(PairingFailureKind.busy);
    _busy = true;
    try {
      if (!await _authorize(request)) {
        throw const PairingFailure(PairingFailureKind.forbidden);
      }
      final response = await _channel
          .invokeMapMethod<Object?, Object?>(request.operation.name, {
            'alias': request.alias,
            if (request.expectedFingerprint != null)
              'expected_fingerprint': request.expectedFingerprint,
            'payload': ?payload,
          });
      if (response == null) {
        throw const PairingFailure(PairingFailureKind.protocol);
      }
      return response;
    } on PairingFailure {
      rethrow;
    } on PlatformException catch (error) {
      throw PairingFailure(switch (error.code) {
        'cancelled' || 'denied' => PairingFailureKind.forbidden,
        'busy' => PairingFailureKind.busy,
        'missing' ||
        'unavailable' ||
        'invalidated' => PairingFailureKind.keyUnavailable,
        'mismatch' => PairingFailureKind.keyMismatch,
        'exists' => PairingFailureKind.conflict,
        'invalid' => PairingFailureKind.invalidRequest,
        _ => PairingFailureKind.keyUnavailable,
      });
    } catch (_) {
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
    } finally {
      _busy = false;
    }
  }

  static bool _keys(Map<Object?, Object?> raw, Set<String> expected) =>
      raw.length == expected.length && raw.keys.every(expected.contains);

  static NativePublicKey _publicKey(
    String alias,
    Map<Object?, Object?> raw,
    Set<String> expected,
  ) {
    final der = raw['public_spki_der'];
    if (!_keys(raw, expected) ||
        raw['alias'] != alias ||
        der is! Uint8List ||
        !_validSpki(der)) {
      throw const PairingFailure(PairingFailureKind.protocol);
    }
    return NativePublicKey._(alias, der);
  }

  static void _checkFingerprint(NativePublicKey key, String fingerprint) {
    if (key.fingerprint != fingerprint) {
      throw const PairingFailure(PairingFailureKind.keyMismatch);
    }
  }

  // A fixed P-256 SPKI header is a wire format constraint, not EC validation.
  // Native Security/AndroidKeyStore generate the curve key; Core verifies it.
  static bool _validSpki(Uint8List der) {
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

  // Only short-form DER sequence of two minimally encoded positive integers.
  // Cryptographic verification is not implemented here.
  static bool _validSignatureDer(Uint8List der) {
    if (der.length < 8 ||
        der.length > 72 ||
        der[0] != 0x30 ||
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

class _BoundNativeSigner implements DeviceKeySigner {
  const _BoundNativeSigner(this.bridge, this.alias, this.fingerprint);
  final NativePairingKeyBridge bridge;
  final String alias, fingerprint;
  @override
  Future<Uint8List> publicKeySpkiDer() async =>
      (await bridge._read(alias, fingerprint)).spkiDer;
  @override
  Future<Uint8List> signP256Sha256Der(Uint8List exactPayload) =>
      bridge._sign(alias, fingerprint, exactPayload);
}
