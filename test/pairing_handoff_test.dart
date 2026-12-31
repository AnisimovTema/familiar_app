import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_handoff.dart';
import 'package:familiar/features/mobile_pairing/data/pairing_proof.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/mobile_scoped/domain/mobile_scoped_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pairing_crypto_fixture.dart';
import 'support/pairing_handoff_fixture.dart';

final origin = Uri.parse('https://127.0.0.1:41234');
final caBytes = utf8.encode('synthetic public CA fixture bytes');
final caDigest = sha256.convert(caBytes).toString();
final initialTime = DateTime.utc(2026, 12, 30, 10);
Matcher failure(PairingFailureKind kind) =>
    isA<PairingFailure>().having((r) => r.kind, 'kind', kind);

class _Transport implements MobilePairingFixtureRepository {
  _Transport(this.now);
  final DateTime Function() now;
  PairedMobileSession? session;
  Completer<void>? delayed;
  bool wrongSession = false;
  int exchanges = 0, clears = 0, disposes = 0;
  final began = Completer<void>();
  @override
  PairedMobileSession? get activeSession => session;
  @override
  Stream<void> get invalidations => const Stream.empty();
  @override
  void clearLocalSession() {
    clears++;
    session = null;
  }

  Future<void> dispose() async {
    disposes++;
  }

  @override
  Future<PairedMobileSession> exchange(
    PairingEnrollment enrollment, {
    DeviceKeySigner signer = const UnavailableDeviceKeySigner(),
  }) async {
    exchanges++;
    final spki = await signer.publicKeySpkiDer();
    final proof = await makePairingProof(enrollment, signer);
    expect(
      verifyFixtureP256(
        spki,
        enrollment.signingPayload,
        decodePairingBase64Url(proof),
      ),
      true,
    );
    if (!began.isCompleted) began.complete();
    if (delayed != null) await delayed!.future;
    return session = PairedMobileSession(
      deviceId: wrongSession ? 'wrong' : enrollment.deviceId,
      sessionId: 'mss_SYNTHETIC_000000',
      generation: enrollment.generation,
      expiresAt: now().add(const Duration(minutes: 15)),
    );
  }

  @override
  Future<PairedMobileSession> verifySession() async => session!;
  @override
  Future<List<MobileChat>> listChats() => throw UnimplementedError();
  @override
  Future<MobileMessagePage> loadMessages({
    required int chatId,
    int? before,
    int limit = 60,
  }) => throw UnimplementedError();
  @override
  Future<PairedConversationCapability> discoverConversation({
    required int chatId,
  }) => throw UnimplementedError();
  @override
  Future<void> revoke() async => clearLocalSession();
}

class _Scenario {
  _Scenario({FixtureHandoffKeyProvider? keyProvider})
    : keys = keyProvider ?? FixtureHandoffKeyProvider() {
    wire = _Transport(() => now);
    coordinator = PairingHandoffCoordinator(
      keyProvider: keys,
      approveFreshKey: () async => true,
      clock: () => now,
      trustSource: (_) async {
        trustCalls++;
        if (trustRelease != null) await trustRelease!.future;
        return anchor;
      },
      approveExchange: (review) async {
        approvals++;
        lastReview = review;
        if (approvalRelease != null) await approvalRelease!.future;
        return approve;
      },
      transportFactory: (_) async {
        factories++;
        if (factoryRelease != null) await factoryRelease!.future;
        return PairingHandoffTransport(wire, wire.dispose);
      },
    );
  }
  final FixtureHandoffKeyProvider keys;
  late _Transport wire;
  late PairingHandoffCoordinator coordinator;
  late PairingHandoffTrustAnchor anchor;
  PairingHandoffReview? lastReview;
  DateTime now = initialTime;
  bool approve = true;
  int trustCalls = 0, approvals = 0, factories = 0;
  Completer<void>? trustRelease, approvalRelease, factoryRelease;

  PairingEnrollment envelope(
    PairingHandoffDraft draft, {
    int generation = 1,
    int? expires,
  }) => fixtureEnrollment(
    origin: origin,
    caSha256: caDigest,
    fingerprint: draft.identity.fingerprint,
    now: now,
    generation: generation,
    expiresAtUnix: expires,
    read: [17, 18],
    converse: [17],
  );
  PairingHandoffTrustAnchor trusted(
    PairingEnrollment e, {
    Uri? url,
    String? ca,
    String? binding,
    String? fingerprint,
    int? generation,
    List<int>? read,
    List<int>? converse,
  }) => PairingHandoffTrustAnchor(
    origin: url ?? origin,
    caPem: caBytes,
    caSha256: ca ?? caDigest,
    coreBindingDigest: binding ?? e.coreBindingDigest,
    deviceId: e.deviceId,
    generation: generation ?? e.generation,
    fingerprint: fingerprint ?? e.keyFingerprint,
    readChatIds: read ?? [17, 18],
    converseChatIds: converse ?? [17],
  );
}

void main() {
  test('missing independent trust source and missing native approval remain unavailable', () async {
    final keys = FixtureHandoffKeyProvider();
    final c = PairingHandoffCoordinator(
      keyProvider: keys,
      approveFreshKey: () async => true,
      clock: () => initialTime,
    );
    final draft = await c.prepare();
    final e = fixtureEnrollment(
      origin: origin,
      caSha256: caDigest,
      fingerprint: draft.identity.fingerprint,
      now: initialTime,
    );
    await expectLater(
      c.exchange(draft, e),
      throwsA(failure(PairingFailureKind.forbidden)),
    );
    expect(keys.signer.signatures, 0);
    final native = PairingHandoffCoordinator(approveFreshKey: () async => true);
    await expectLater(
      native.prepare(),
      throwsA(failure(PairingFailureKind.forbidden)),
    );
  });
  test(
    'expiry while transport factory pending closes it before any exchange',
    () async {
      final s = _Scenario()..factoryRelease = Completer<void>();
      final draft = await s.coordinator.prepare();
      final e = s.envelope(draft);
      s.anchor = s.trusted(e);
      final pending = s.coordinator.exchange(draft, e);
      await Future<void>.delayed(Duration.zero);
      expect(s.factories, 1);
      s.now = s.now.add(const Duration(seconds: 301));
      s.factoryRelease!.complete();
      await expectLater(
        pending,
        throwsA(failure(PairingFailureKind.expiredEnrollment)),
      );
      expect(s.wire.exchanges, 0);
      expect(s.wire.disposes, 1);
      expect(s.keys.signer.signatures, 0);
    },
  );

  test(
    'default deny does not create key or open transport; one shot',
    () async {
      final keys = FixtureHandoffKeyProvider();
      final c = PairingHandoffCoordinator(keyProvider: keys);
      await expectLater(
        c.prepare(),
        throwsA(failure(PairingFailureKind.forbidden)),
      );
      expect(keys.creates, 0);
      expect(c.stage, PairingHandoffStage.failed);
      await expectLater(
        c.prepare(),
        throwsA(failure(PairingFailureKind.conflict)),
      );
    },
  );
  test('fresh high entropy identity, copied public bytes, independent exact review, one shot exchange and close', () async {
    final s = _Scenario(), another = _Scenario();
    final draft = await s.coordinator.prepare(),
        other = await another.coordinator.prepare();
    expect(
      draft.identity.alias,
      matches(r'^familiar\.pairing\.v1\.[a-f0-9]{32}$'),
    );
    expect(draft.identity.alias, isNot(other.identity.alias));
    final copy = draft.identity.spkiDer;
    copy[0] = 0;
    expect(draft.identity.spkiDer[0], 0x30);
    final env = s.envelope(draft);
    s.anchor = s.trusted(env);
    await expectLater(
      s.coordinator.exchange(other, env),
      throwsA(failure(PairingFailureKind.forbidden)),
    );
    final connection = await s.coordinator.exchange(draft, env);
    expect(s.lastReview!.identity, same(draft.identity));
    expect(
      s.lastReview!.payloadSha256,
      sha256.convert(env.signingPayload).toString(),
    );
    expect(s.lastReview!.readChatIds, [17, 18]);
    expect(s.lastReview!.converseChatIds, [17]);
    expect(s.wire.exchanges, 1);
    expect(s.keys.signer.signatures, 1);
    expect(s.coordinator.stage, PairingHandoffStage.completed);
    expect(s.coordinator.recoveryIdentity, isNull);
    expect(connection.session.deviceId, env.deviceId);
    await expectLater(
      s.coordinator.exchange(draft, env),
      throwsA(failure(PairingFailureKind.forbidden)),
    );
    await connection.close();
    await connection.close();
    expect(s.wire.activeSession, isNull);
    expect(s.wire.disposes, 1);
    await another.coordinator.cancel();
  });
  test('wrong independent origin/CA/binding/key/generation/grants deny before review or wire', () async {
    final variants =
        <PairingHandoffTrustAnchor Function(_Scenario, PairingEnrollment)>[
          (s, e) => s.trusted(e, url: Uri.parse('https://127.0.0.1:41235')),
          (s, e) => s.trusted(e, ca: 'b' * 64),
          (s, e) => s.trusted(e, binding: 'b' * 64),
          (s, e) => s.trusted(e, fingerprint: 'b' * 64),
          (s, e) => s.trusted(e, generation: 2),
          (s, e) => s.trusted(e, read: [17, 18, 19]),
          (s, e) => s.trusted(e, converse: [18]),
        ];
    for (final variant in variants) {
      final s = _Scenario(), draft = await s.coordinator.prepare();
      final env = s.envelope(draft);
      s.anchor = variant(s, env);
      await expectLater(
        s.coordinator.exchange(draft, env),
        throwsA(isA<PairingFailure>()),
      );
      expect(s.approvals, 0);
      expect(s.factories, 0);
      expect(s.keys.signer.signatures, 0);
      expect(s.coordinator.recoveryIdentity, same(draft.identity));
    }
  });
  test(
    'human denial and expiry during human review cannot sign or open transport',
    () async {
      final denied = _Scenario()..approve = false;
      final first = await denied.coordinator.prepare();
      final e = denied.envelope(first);
      denied.anchor = denied.trusted(e);
      await expectLater(
        denied.coordinator.exchange(first, e),
        throwsA(failure(PairingFailureKind.forbidden)),
      );
      expect(denied.factories, 0);
      expect(denied.keys.signer.signatures, 0);
      final expired = _Scenario()..approvalRelease = Completer<void>();
      final draft = await expired.coordinator.prepare();
      final env = expired.envelope(draft);
      expired.anchor = expired.trusted(env);
      final pending = expired.coordinator.exchange(draft, env);
      await Future<void>.delayed(Duration.zero);
      expect(expired.approvals, 1);
      expired.now = expired.now.add(const Duration(seconds: 301));
      expired.approvalRelease!.complete();
      await expectLater(
        pending,
        throwsA(failure(PairingFailureKind.expiredEnrollment)),
      );
      expect(expired.factories, 0);
      expect(expired.keys.signer.signatures, 0);
    },
  );
  test('cancel while key creation pending leaves exact public recovery handle only', () async {
    final release = Completer<void>(),
        keys = FixtureHandoffKeyProvider(release: release);
    final s = _Scenario(keyProvider: keys);
    final pending = s.coordinator.prepare();
    await Future<void>.delayed(Duration.zero);
    expect(keys.creates, 1);
    await s.coordinator.cancel();
    release.complete();
    await expectLater(pending, throwsA(failure(PairingFailureKind.disposed)));
    expect(s.coordinator.stage, PairingHandoffStage.cancelled);
    expect(s.coordinator.recoveryIdentity!.alias, keys.alias);
    expect(
      s.coordinator.recoveryIdentity!.fingerprint,
      keys.signer.fingerprint,
    );
    expect(keys.signer.signatures, 0);
  });
  test('provider wrong alias is not accepted as a recovery key', () async {
    final s = _Scenario(
      keyProvider: FixtureHandoffKeyProvider()..wrongAlias = true,
    );
    await expectLater(
      s.coordinator.prepare(),
      throwsA(failure(PairingFailureKind.protocol)),
    );
    expect(s.coordinator.recoveryIdentity, isNull);
  });
  test(
    'cancel during independent trust or transport creation never sends',
    () async {
      final s = _Scenario()..trustRelease = Completer<void>();
      final draft = await s.coordinator.prepare();
      final env = s.envelope(draft);
      s.anchor = s.trusted(env);
      final pending = s.coordinator.exchange(draft, env);
      await Future<void>.delayed(Duration.zero);
      expect(s.trustCalls, 1);
      await s.coordinator.cancel();
      s.trustRelease!.complete();
      await expectLater(pending, throwsA(failure(PairingFailureKind.disposed)));
      expect(s.factories, 0);
      final later = _Scenario()..factoryRelease = Completer<void>();
      final other = await later.coordinator.prepare();
      final e = later.envelope(other);
      later.anchor = later.trusted(e);
      final late = later.coordinator.exchange(other, e);
      await Future<void>.delayed(Duration.zero);
      expect(later.factories, 1);
      await later.coordinator.cancel();
      later.factoryRelease!.complete();
      await expectLater(late, throwsA(failure(PairingFailureKind.disposed)));
      expect(later.wire.exchanges, 0);
      expect(later.wire.disposes, 1);
    },
  );
  test('cancel during pending exchange suppresses and clears even late session, dispose once', () async {
    final s = _Scenario();
    final draft = await s.coordinator.prepare();
    final env = s.envelope(draft);
    s.anchor = s.trusted(env);
    s.wire.delayed = Completer<void>();
    final pending = s.coordinator.exchange(draft, env);
    await s.wire.began.future;
    await s.coordinator.cancel();
    expect(s.wire.disposes, 1);
    s.wire.delayed!.complete();
    await expectLater(pending, throwsA(failure(PairingFailureKind.disposed)));
    expect(s.wire.activeSession, isNull);
    expect(s.wire.disposes, 1);
    expect(s.coordinator.recoveryIdentity, same(draft.identity));
  });
  test(
    'unexpected returned session fails closed and clears transport',
    () async {
      final s = _Scenario();
      final draft = await s.coordinator.prepare();
      final env = s.envelope(draft);
      s.anchor = s.trusted(env);
      s.wire.wrongSession = true;
      await expectLater(
        s.coordinator.exchange(draft, env),
        throwsA(failure(PairingFailureKind.protocol)),
      );
      expect(s.wire.activeSession, isNull);
      expect(s.wire.disposes, 1);
      expect(s.coordinator.stage, PairingHandoffStage.failed);
    },
  );
}
