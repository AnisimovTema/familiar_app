import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../mobile_scoped/domain/mobile_scoped_repository.dart';
import '../domain/mobile_pairing.dart';
import 'mobile_pairing_fixture_client.dart';
import 'native_device_key_signer.dart';
import 'pairing_proof.dart';

/// Public recovery handle only. It never contains a private key, bearer,
/// credential, trust proof or permission to delete a device key.
class PairingPublicIdentity {
  PairingPublicIdentity({required this.alias, required List<int> spkiDer})
    : _spki = Uint8List.fromList(spkiDer);
  final String alias;
  final Uint8List _spki;
  Uint8List get spkiDer => Uint8List.fromList(_spki);
  String get fingerprint => sha256.convert(_spki).toString();
}

class PairingPreparedKey {
  const PairingPreparedKey(this.identity, this.signer);
  final PairingPublicIdentity identity;
  final DeviceKeySigner signer;
}

abstract interface class PairingFreshKeyProvider {
  Future<PairingPreparedKey> createFresh(String alias);
}

/// Current native key bridge remains hard-disabled on both platforms.
/// Even a positive application approval cannot enable that platform gate.
class NativePairingFreshKeyProvider implements PairingFreshKeyProvider {
  NativePairingFreshKeyProvider({NativePairingKeyBridge? bridge})
    : _bridge = bridge ?? NativePairingKeyBridge();
  final NativePairingKeyBridge _bridge;

  @override
  Future<PairingPreparedKey> createFresh(String alias) async {
    final key = await _bridge.create(alias);
    final identity = PairingPublicIdentity(
      alias: key.alias,
      spkiDer: key.spkiDer,
    );
    return PairingPreparedKey(
      identity,
      _bridge.bind(alias: alias, expectedFingerprint: identity.fingerprint),
    );
  }
}

class PairingHandoffDraft {
  const PairingHandoffDraft._(this.identity);
  final PairingPublicIdentity identity;
}

/// Trusted context supplied by a separately authenticated owner channel.
/// This type alone is NOT owner authentication or evidence of consent. The
/// coordinator does not derive trust from the untrusted enrollment envelope.
class PairingHandoffTrustAnchor {
  PairingHandoffTrustAnchor({
    required this.origin,
    required List<int> caPem,
    required this.caSha256,
    required this.coreBindingDigest,
    required this.deviceId,
    required this.generation,
    required this.fingerprint,
    required List<int> readChatIds,
    required List<int> converseChatIds,
  }) : _ca = Uint8List.fromList(caPem),
       readChatIds = List.unmodifiable(readChatIds),
       converseChatIds = List.unmodifiable(converseChatIds);
  final Uri origin;
  final Uint8List _ca;
  Uint8List get caPem => Uint8List.fromList(_ca);
  final String caSha256, coreBindingDigest, deviceId, fingerprint;
  final int generation;
  final List<int> readChatIds, converseChatIds;
}

typedef PairingHandoffTrustSource = Future<PairingHandoffTrustAnchor> Function(
  PairingHandoffDraft draft,
);

/// Exact non-secret human review material. A local PIN is not authority.
class PairingHandoffReview {
  PairingHandoffReview({
    required this.identity,
    required this.origin,
    required this.coreBindingDigest,
    required this.payloadSha256,
    required this.deviceId,
    required this.generation,
    required this.expiresAt,
    required List<int> readChatIds,
    required List<int> converseChatIds,
  }) : readChatIds = List.unmodifiable(readChatIds),
       converseChatIds = List.unmodifiable(converseChatIds);
  final PairingPublicIdentity identity;
  final Uri origin;
  final String coreBindingDigest, payloadSha256, deviceId;
  final int generation;
  final DateTime expiresAt;
  final List<int> readChatIds, converseChatIds;
}

/// Owns a single lab transport. Closing clears local authority synchronously,
/// then disposes that transport. This is not a claim of server-side revoke.
class PairingHandoffTransport {
  PairingHandoffTransport(this.repository, Future<void> Function() dispose)
    : _dispose = dispose;
  final MobilePairingFixtureRepository repository;
  final Future<void> Function() _dispose;
  Future<void>? _closing;

  factory PairingHandoffTransport.trustedLoopback(
    PairingHandoffTrustAnchor anchor, {
    required MobileSessionBearerStore bearerStore,
    bool enableMockTextFixture = false,
    DateTime Function()? clock,
  }) {
    final client = MobilePairingFixtureClient.trustedLoopback(
      origin: anchor.origin,
      trustedCaPem: anchor.caPem,
      approvedCaSha256: anchor.caSha256,
      bearerStore: bearerStore,
      enableMockTextFixture: enableMockTextFixture,
      clock: clock,
    );
    return PairingHandoffTransport(client, client.dispose);
  }

  Future<void> close() async {
    try {
      try {
        // Repeat the local clear even after disposal if an injected transport
        // attempts to publish a late session. Dispose itself is one-shot.
        repository.clearLocalSession();
      } finally {
        await (_closing ??= _dispose());
      }
    } on PairingFailure {
      rethrow;
    } catch (_) {
      throw const PairingFailure(PairingFailureKind.unavailable);
    }
  }
}

typedef PairingHandoffTransportFactory =
    Future<PairingHandoffTransport> Function(PairingHandoffTrustAnchor anchor);

class PairingHandoffConnection {
  const PairingHandoffConnection._(this.identity, this.session, this.transport);
  final PairingPublicIdentity identity;
  final PairedMobileSession session;
  final PairingHandoffTransport transport;
  Future<void> close() => transport.close();
}

enum PairingHandoffStage {
  idle,
  preparing,
  prepared,
  exchanging,
  completed,
  cancelled,
  failed,
}

Future<bool> _denyFresh() async => false;
Future<bool> _denyReview(PairingHandoffReview _) async => false;
Future<PairingHandoffTrustAnchor> _noTrust(PairingHandoffDraft _) async =>
    throw const PairingFailure(PairingFailureKind.forbidden);
Future<PairingHandoffTransport> _noTransport(
  PairingHandoffTrustAnchor _,
) async => throw const PairingFailure(PairingFailureKind.unavailable);

/// One-shot orchestration of the already reviewed synthetic pairing protocol.
/// There is deliberately no production trust source, enrollment endpoint,
/// credential persistence, recovery alias reuse, or default application entry.
class PairingHandoffCoordinator {
  PairingHandoffCoordinator({
    PairingFreshKeyProvider? keyProvider,
    Future<bool> Function()? approveFreshKey,
    PairingHandoffTrustSource? trustSource,
    Future<bool> Function(PairingHandoffReview)? approveExchange,
    PairingHandoffTransportFactory? transportFactory,
    DateTime Function()? clock,
  }) : _keys = keyProvider ?? NativePairingFreshKeyProvider(),
       _approveFresh = approveFreshKey ?? _denyFresh,
       _trust = trustSource ?? _noTrust,
       _approveExchange = approveExchange ?? _denyReview,
       _transport = transportFactory ?? _noTransport,
       _clock = clock ?? DateTime.now;

  final PairingFreshKeyProvider _keys;
  final Future<bool> Function() _approveFresh;
  final PairingHandoffTrustSource _trust;
  final Future<bool> Function(PairingHandoffReview) _approveExchange;
  final PairingHandoffTransportFactory _transport;
  final DateTime Function() _clock;
  PairingHandoffStage _stage = PairingHandoffStage.idle;
  PairingHandoffStage get stage => _stage;
  PairingHandoffDraft? _draft;
  PairingPreparedKey? _key;
  PairingHandoffTransport? _activeTransport;
  PairingPublicIdentity? _orphan;

  /// Public metadata for separately authorized inspection/deletion only.
  PairingPublicIdentity? get recoveryIdentity => _orphan;
  int _epoch = 0;

  static String _freshAlias() {
    final random = Random.secure();
    return 'familiar.pairing.v1.${List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
  }

  void _requireEpoch(int epoch) {
    if (epoch != _epoch || _stage == PairingHandoffStage.cancelled) {
      throw const PairingFailure(PairingFailureKind.disposed);
    }
  }

  Future<PairingHandoffDraft> prepare() async {
    if (_stage != PairingHandoffStage.idle) {
      throw const PairingFailure(PairingFailureKind.conflict);
    }
    _stage = PairingHandoffStage.preparing;
    final epoch = ++_epoch;
    PairingPreparedKey? created;
    String? requestedAlias;
    try {
      if (!await _approveFresh()) {
        throw const PairingFailure(PairingFailureKind.forbidden);
      }
      _requireEpoch(epoch);
      final alias = _freshAlias();
      requestedAlias = alias;
      created = await _keys.createFresh(alias);
      if (created.identity.alias != alias ||
          !_validSpki(created.identity.spkiDer)) {
        throw const PairingFailure(PairingFailureKind.protocol);
      }
      _requireEpoch(epoch);
      final draft = PairingHandoffDraft._(created.identity);
      _draft = draft;
      _key = created;
      _stage = PairingHandoffStage.prepared;
      return draft;
    } catch (error) {
      if (created != null &&
          created.identity.alias == requestedAlias &&
          _validSpki(created.identity.spkiDer)) {
        _orphan = created.identity;
      }
      _key = null;
      if (_epoch == epoch) _stage = PairingHandoffStage.failed;
      _requireEpoch(epoch);
      if (error is PairingFailure) rethrow;
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
    }
  }

  Future<PairingHandoffConnection> exchange(
    PairingHandoffDraft draft,
    PairingEnrollment enrollment,
  ) async {
    if (_stage != PairingHandoffStage.prepared || !identical(draft, _draft)) {
      throw const PairingFailure(PairingFailureKind.forbidden);
    }
    final key = _key;
    if (key == null) {
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
    }
    _key = null;
    _stage = PairingHandoffStage.exchanging;
    final epoch = ++_epoch;
    PairingHandoffTransport? transport;
    try {
      final anchor = await _trust(draft);
      _requireEpoch(epoch);
      final review = _validate(draft.identity, enrollment, anchor);
      if (!await _approveExchange(review)) {
        throw const PairingFailure(PairingFailureKind.forbidden);
      }
      _requireEpoch(epoch);
      _validate(
        draft.identity,
        enrollment,
        anchor,
      ); // expiry after human review
      transport = await _transport(anchor);
      _requireEpoch(epoch);
      _activeTransport = transport;
      _validate(
        draft.identity,
        enrollment,
        anchor,
      ); // expiry after provisioning
      final session = await transport.repository.exchange(
        enrollment,
        signer: key.signer,
      );
      _requireEpoch(epoch);
      final current = transport.repository.activeSession;
      if (session.deviceId != anchor.deviceId ||
          session.generation != anchor.generation ||
          session.actorId != 'owner-local' ||
          session.scope != 'chat.read' ||
          !RegExp(r'^mss_[A-Za-z0-9_-]{16}$').hasMatch(session.sessionId) ||
          !session.expiresAt.isAfter(_clock()) ||
          session.expiresAt.difference(_clock()) >
              const Duration(seconds: 910) ||
          current == null ||
          current.sessionId != session.sessionId ||
          current.deviceId != session.deviceId ||
          current.generation != session.generation ||
          current.actorId != session.actorId ||
          current.scope != session.scope ||
          current.expiresAt != session.expiresAt) {
        throw const PairingFailure(PairingFailureKind.protocol);
      }
      _activeTransport = null; // ownership transfers to result
      _draft = null;
      _stage = PairingHandoffStage.completed;
      return PairingHandoffConnection._(key.identity, session, transport);
    } catch (error) {
      _orphan = draft.identity;
      _draft = null;
      _activeTransport = null;
      if (_epoch == epoch) _stage = PairingHandoffStage.failed;
      if (transport != null) {
        try {
          await transport.close();
        } catch (_) {
          // Local authority is already closed; no raw transport error.
        }
      }
      _requireEpoch(epoch);
      if (error is PairingFailure) rethrow;
      throw const PairingFailure(PairingFailureKind.unavailable);
    }
  }

  Future<void> cancel() async {
    if (_stage == PairingHandoffStage.completed ||
        _stage == PairingHandoffStage.cancelled ||
        _stage == PairingHandoffStage.failed) {
      return;
    }
    _epoch++;
    _stage = PairingHandoffStage.cancelled;
    _orphan = _draft?.identity ?? _orphan;
    _draft = null;
    _key = null;
    final transport = _activeTransport;
    _activeTransport = null;
    if (transport != null) await transport.close();
  }

  PairingHandoffReview _validate(
    PairingPublicIdentity identity,
    PairingEnrollment enrollment,
    PairingHandoffTrustAnchor anchor,
  ) {
    final origin = anchor.origin;
    if (origin.scheme != 'https' ||
        !const ['127.0.0.1', '::1'].contains(origin.host) ||
        !origin.hasPort ||
        origin.port < 1 ||
        origin.port > 65535 ||
        origin.userInfo.isNotEmpty ||
        origin.hasQuery ||
        origin.hasFragment ||
        (origin.path.isNotEmpty && origin.path != '/') ||
        anchor._ca.isEmpty ||
        anchor._ca.length > 65536 ||
        sha256.convert(anchor._ca).toString() != anchor.caSha256) {
      throw const PairingFailure(PairingFailureKind.originMismatch);
    }
    if (identity.fingerprint != anchor.fingerprint ||
        anchor.fingerprint != enrollment.keyFingerprint) {
      throw const PairingFailure(PairingFailureKind.keyMismatch);
    }
    if (anchor.deviceId != enrollment.deviceId ||
        anchor.generation != enrollment.generation ||
        anchor.coreBindingDigest != enrollment.coreBindingDigest ||
        !_sameIds(anchor.readChatIds, enrollment.readChatIds) ||
        !_sameIds(anchor.converseChatIds, enrollment.converseChatIds)) {
      throw const PairingFailure(PairingFailureKind.invalidEnrollment);
    }
    validatePairingEnvelope(enrollment, origin, anchor.caSha256, _clock());
    return PairingHandoffReview(
      identity: identity,
      origin: origin,
      coreBindingDigest: anchor.coreBindingDigest,
      payloadSha256: sha256.convert(enrollment.signingPayload).toString(),
      deviceId: anchor.deviceId,
      generation: anchor.generation,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        enrollment.expiresAtUnix * 1000,
        isUtc: true,
      ),
      readChatIds: enrollment.readChatIds,
      converseChatIds: enrollment.converseChatIds,
    );
  }

  static bool _sameIds(List<int> a, List<int> b) =>
      a.length == b.length &&
      a.toSet().length == a.length &&
      b.toSet().length == b.length &&
      a.toSet().containsAll(b);

  static bool _validSpki(Uint8List bytes) {
    // Standard P-256 SPKI header only. Native generation/Core validation
    // remains responsible for actual elliptic curve cryptographic validity.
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
    return bytes.length == 91 &&
        header.asMap().entries.every((e) => bytes[e.key] == e.value);
  }
}
