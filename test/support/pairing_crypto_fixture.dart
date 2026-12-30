import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:asn1lib/asn1lib.dart';
import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/mobile_scoped/domain/mobile_scoped_repository.dart';
import 'package:pointycastle/export.dart' as pc;

/// Test only: ephemeral in-memory P-256 key and established PointyCastle
/// ECDSA SHA-256/RFC6979, ASN.1 library DER encoding. No private-key export.
class FixtureP256Signer implements DeviceKeySigner {
  FixtureP256Signer() {
    final domain = pc.ECDomainParameters('prime256v1');
    final secure = pc.FortunaRandom()..seed(pc.KeyParameter(randomBytes(32)));
    final generator = pc.ECKeyGenerator()
      ..init(
        pc.ParametersWithRandom(pc.ECKeyGeneratorParameters(domain), secure),
      );
    final keys = generator.generateKeyPair();
    _private = keys.privateKey;
    final algorithm = ASN1Sequence()
      ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.10045.2.1'))
      ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.10045.3.1.7'));
    _public = Uint8List.fromList(
      (ASN1Sequence()
            ..add(algorithm)
            ..add(ASN1BitString(keys.publicKey.Q!.getEncoded(false))))
          .encodedBytes,
    );
  }
  late final pc.ECPrivateKey _private;
  late final Uint8List _public;
  Uint8List? lastPayload;
  int signatures = 0;
  @override
  Future<Uint8List> publicKeySpkiDer() async => Uint8List.fromList(_public);
  String get fingerprint => sha256.convert(_public).toString();
  @override
  Future<Uint8List> signP256Sha256Der(Uint8List exactPayload) async {
    signatures++;
    lastPayload = Uint8List.fromList(exactPayload);
    final signer = pc.ECDSASigner(
      pc.SHA256Digest(),
      pc.HMac(pc.SHA256Digest(), 64),
    )..init(true, pc.PrivateKeyParameter<pc.ECPrivateKey>(_private));
    final signature = signer.generateSignature(exactPayload) as pc.ECSignature;
    final sequence = ASN1Sequence()
      ..add(ASN1Integer(signature.r))
      ..add(ASN1Integer(signature.s));
    return Uint8List.fromList(sequence.encodedBytes);
  }
}

Uint8List randomBytes(int count) {
  final random = Random.secure();
  return Uint8List.fromList(List.generate(count, (_) => random.nextInt(256)));
}

bool verifyFixtureP256(Uint8List spki, Uint8List payload, Uint8List der) {
  try {
    final spkiParser = ASN1Parser(spki);
    final outer = spkiParser.nextObject() as ASN1Sequence;
    if (spkiParser.hasNext() || outer.elements.length != 2) return false;
    final algorithm = outer.elements[0] as ASN1Sequence;
    if (algorithm.elements.length != 2) return false;
    if ((algorithm.elements[0] as ASN1ObjectIdentifier).identifier !=
            '1.2.840.10045.2.1' ||
        (algorithm.elements[1] as ASN1ObjectIdentifier).identifier !=
            '1.2.840.10045.3.1.7') {
      return false;
    }
    final pointBytes = outer.elements[1] as ASN1BitString;
    if (pointBytes.unusedbits != 0 ||
        pointBytes.stringValue.length != 65 ||
        pointBytes.stringValue.first != 4) {
      return false;
    }
    final domain = pc.ECDomainParameters('prime256v1');
    final point = domain.curve.decodePoint(pointBytes.stringValue);
    if (point == null || point.isInfinity) return false;
    final parser = ASN1Parser(der);
    final signature = parser.nextObject() as ASN1Sequence;
    if (parser.hasNext() || signature.elements.length != 2) return false;
    final r = (signature.elements[0] as ASN1Integer).valueAsBigInteger,
        s = (signature.elements[1] as ASN1Integer).valueAsBigInteger;
    final canonical = ASN1Sequence()
      ..add(ASN1Integer(r))
      ..add(ASN1Integer(s));
    if (pairingBase64Url(canonical.encodedBytes) != pairingBase64Url(der)) {
      return false;
    }
    final verifier = pc.ECDSASigner(pc.SHA256Digest())
      ..init(
        false,
        pc.PublicKeyParameter<pc.ECPublicKey>(pc.ECPublicKey(point, domain)),
      );
    return verifier.verifySignature(payload, pc.ECSignature(r, s));
  } catch (_) {
    return false;
  }
}

class FixtureBearerVault implements MobileSessionBearerStore {
  String? value;
  @override
  String? read() => value;
  @override
  void replace(String bearer) => value = bearer;
  @override
  void clear() => value = null;
}

/// Creates only local unregistered test envelope. Core interop uses its actual
/// bootstrap envelope, not this generated JSON. Never use as real credentials.
PairingEnrollment fixtureEnrollment({
  required Uri origin,
  required String caSha256,
  required String fingerprint,
  required DateTime now,
  int generation = 1,
  int? expiresAtUnix,
  String? bearer,
  String deviceId = 'mdv_DEMO_ONLY_000000',
  List<int> read = const [17],
  List<int> converse = const [17],
  String? binding,
  Uint8List? payload,
}) {
  final code = bearer ?? 'asm2e_${pairingBase64Url(randomBytes(32))}';
  final expiry =
      expiresAtUnix ??
      now.add(const Duration(seconds: 300)).millisecondsSinceEpoch ~/ 1000;
  final coreBinding = binding ?? 'a' * 64;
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
  final exact =
      payload ??
      Uint8List.fromList(
        ascii.encode(
          'Assistessa/Familiar/Pairing/v1\u0000${jsonEncode({'actor_id': 'owner-local', 'core_binding_sha256': coreBinding, 'credential_sha256': sha256.convert(ascii.encode(code)).toString(), 'device_id': deviceId, 'expires_at': expiry, 'generation': generation, 'grants_sha256': grants, 'key_fingerprint': fingerprint})}',
        ),
      );
  return PairingEnrollment(
    approvedOrigin: origin,
    approvedCaSha256: caSha256,
    deviceId: deviceId,
    generation: generation,
    expiresAtUnix: expiry,
    bearer: code,
    signingPayload: exact,
    keyFingerprint: fingerprint,
    readChatIds: read,
    converseChatIds: converse,
    coreBindingDigest: coreBinding,
  );
}
