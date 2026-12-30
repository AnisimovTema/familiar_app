import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:familiar/features/exact_plan/domain/exact_plan.dart';
import 'package:familiar/features/exact_plan/domain/exact_plan_lab_ledger.dart';
import 'package:familiar/features/exact_plan/presentation/exact_plan_review_bloc.dart';
import 'package:familiar/features/mobile_pairing/data/native_device_key_signer.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pairing_crypto_fixture.dart';

final vector =
    jsonDecode(
          File('test/fixtures/mobile_exact_plan_v0.6.json').readAsStringSync(),
        )
        as Map<String, dynamic>;
const fixtureNow = 10000;
final binding = 'ab' * 32;
final planId = 'mpl_${'A' * 22}';
final device = 'mdv_${'B' * 16}';
final session = 'mss_${'D' * 16}';
final grant = 'mag_${'E' * 22}';
final challenge = 'mac_${'C' * 43}';
const fingerprint =
    'f543dc98a2bdcee48e16dcf500838b1136436eec16a5c31dd52dc3ca35605161';
Matcher failure(ExactPlanFailureKind kind) =>
    isA<ExactPlanFailure>().having((e) => e.kind, 'kind', kind);
Uint8List get planBytes => decodeExactPlanBase64Url(
  vector['plan_canonical_b64url'] as String,
  maximum: 2048,
);
Uint8List get payloadBytes => decodeExactPlanBase64Url(
  vector['signing_payload_b64url'] as String,
  maximum: 2048,
);
Map<String, dynamic> get planMap =>
    jsonDecode(ascii.decode(planBytes)) as Map<String, dynamic>;
Map<String, dynamic> get payloadMap =>
    jsonDecode(ascii.decode(payloadBytes).substring(exactPlanDomain.length))
        as Map<String, dynamic>;

ExactPlanLabScope scope({
  bool read = true,
  bool action = true,
  int chat = 7,
  int revision = 2,
  String? deviceId,
  String? sessionId,
  String? grantId,
  int generation = 3,
  int sessionExpiry = 10120,
  String keyFingerprint = fingerprint,
  String? expectedPlanId,
  String actor = 'owner-local',
  String? coreBinding,
}) => ExactPlanLabScope(
  actorId: actor,
  deviceId: deviceId ?? device,
  generation: generation,
  chatId: chat,
  sessionId: sessionId ?? session,
  sessionExpiresAt: sessionExpiry,
  grantId: grantId ?? grant,
  coreBindingDigest: coreBinding ?? binding,
  keyFingerprint: keyFingerprint,
  planId: expectedPlanId ?? planId,
  revision: revision,
  readGranted: read,
  actionGranted: action,
);

ExactPlanEnvelope envelope({
  List<int>? plan,
  List<int>? payload,
  String? planDigest,
  String? payloadDigest,
  String? challengeId,
  int expires = 10090,
}) {
  final p = plan ?? planBytes, q = payload ?? payloadBytes;
  return ExactPlanEnvelope(
    challengeId: challengeId ?? challenge,
    expiresAt: expires,
    planCanonicalBase64: exactPlanBase64Url(p),
    planDigest: planDigest ?? sha256.convert(p).toString(),
    signingPayloadBase64: exactPlanBase64Url(q),
    payloadDigest: payloadDigest ?? sha256.convert(q).toString(),
  );
}

List<int> payloadOf(Map<String, dynamic> map) => [
  ...ascii.encode(exactPlanDomain),
  ...encodeExactPlanCanonical(map.cast<String, Object>()),
];
ExactPlanReview parse({
  ExactPlanEnvelope? input,
  ExactPlanLabScope? expected,
  int now = fixtureNow,
}) => parseExactPlanReview(
  input ?? envelope(),
  expected ?? scope(),
  nowUnix: now,
);

void main() {
  test(
    'Core expired public vector canonical bytes/digests and standard DER P-256 signature verify offline',
    () {
      final spki = decodeExactPlanBase64Url(
        vector['public_key_spki_der_b64url'] as String,
        maximum: 512,
      );
      final sig = decodeExactPlanBase64Url(
        vector['signature_der_b64url'] as String,
        maximum: 72,
      );
      expect(sha256.convert(spki).toString(), fingerprint);
      expect(sha256.convert(planBytes).toString(), vector['plan_sha256']);
      expect(
        sha256.convert(payloadBytes).toString(),
        vector['signing_payload_sha256'],
      );
      expect(
        encodeExactPlanCanonical(planMap.cast<String, Object>()),
        planBytes,
      );
      final review =
          parse(); // Historical synthetic clock ONLY, not actual authorization.
      expect(review.plan.value, 'Тест ї 42');
      expect(review.plan.operation, 'fixture.record');
      expect(review.plan.target, 'fixture_demo');
      expect(review.planBytes, planBytes);
      expect(review.signingPayload, payloadBytes);
      expect(verifyFixtureP256(spki, review.signingPayload, sig), isTrue);
      final changed = Uint8List.fromList(review.signingPayload)
        ..[review.signingPayload.length - 1] ^= 1;
      expect(verifyFixtureP256(spki, changed, sig), isFalse);
      review.planBytes[0] = 0xff;
      expect(review.planBytes.first, 0x7b);
      expect(
        () => parse(now: DateTime.now().millisecondsSinceEpoch ~/ 1000),
        throwsA(failure(ExactPlanFailureKind.expired)),
      );
    },
  );

  test(
    'public signature wrong key/modified DER/noncanonical base64 fail; native pairing signer refuses this domain',
    () async {
      final spki = decodeExactPlanBase64Url(
        vector['public_key_spki_der_b64url'] as String,
        maximum: 512,
      );
      final sig = decodeExactPlanBase64Url(
        vector['signature_der_b64url'] as String,
        maximum: 72,
      );
      final other = FixtureP256Signer();
      expect(
        verifyFixtureP256(await other.publicKeySpkiDer(), payloadBytes, sig),
        isFalse,
      );
      final changed = Uint8List.fromList(sig)..[sig.length - 1] ^= 1;
      expect(verifyFixtureP256(spki, payloadBytes, changed), isFalse);
      expect(
        verifyFixtureP256(spki, payloadBytes, Uint8List.fromList([...sig, 0])),
        isFalse,
      );
      expect(
        () => decodeExactPlanBase64Url(
          '${exactPlanBase64Url(sig)}=',
          maximum: 72,
        ),
        throwsA(failure(ExactPlanFailureKind.encoding)),
      );
      expect(
        () => decodeExactPlanBase64Url('AB', maximum: 10),
        throwsA(failure(ExactPlanFailureKind.encoding)),
      );
      var authorizationCalls = 0;
      final signer =
          NativePairingKeyBridge(
            authorize: (_) async {
              authorizationCalls++;
              return true;
            },
          ).bind(
            alias: 'familiar.pairing.v1.0123456789abcdef0123456789abcdef',
            expectedFingerprint: fingerprint,
          );
      await expectLater(
        signer.signP256Sha256Der(payloadBytes),
        throwsA(
          isA<PairingFailure>().having(
            (e) => e.kind,
            'kind',
            PairingFailureKind.invalidRequest,
          ),
        ),
      );
      expect(authorizationCalls, 0);
    },
  );

  test(
    'canonical equality rejects duplicate/unknown fields, raw Unicode, order, whitespace and unsafe numeric forms',
    () {
      final raw = ascii.decode(planBytes);
      for (final altered in [
        '${raw.substring(0, raw.length - 1)},"actor_id":"owner-local"}',
        raw.replaceFirst('{', '{ '),
        raw.replaceFirst('"chat_id":7', '"chat_id":7.0'),
        raw.replaceFirst('"chat_id":7', '"chat_id":7e0'),
        raw.replaceFirst(r'\u0422', r'\u0422'.toUpperCase()),
        raw.replaceFirst(
          '"actor_id":"owner-local","chat_id":7',
          '"chat_id":7,"actor_id":"owner-local"',
        ),
      ]) {
        expect(
          () => parse(input: envelope(plan: ascii.encode(altered))),
          throwsA(isA<ExactPlanFailure>()),
        );
      }
      final rawUnicode = utf8.encode(raw.replaceFirst(r'\u0422', 'Т'));
      expect(
        () => parse(input: envelope(plan: rawUnicode)),
        throwsA(failure(ExactPlanFailureKind.encoding)),
      );
      final unknown = planMap..['extra'] = 'bad';
      expect(
        () => parse(
          input: envelope(
            plan: encodeExactPlanCanonical(unknown.cast<String, Object>()),
          ),
        ),
        throwsA(failure(ExactPlanFailureKind.shape)),
      );
      final unsafe = planMap..['chat_id'] = 9007199254740993;
      expect(
        () => parse(
          input: envelope(
            plan: encodeExactPlanCanonical(unsafe.cast<String, Object>()),
          ),
        ),
        throwsA(failure(ExactPlanFailureKind.shape)),
      );
    },
  );

  test(
    'Python ensure_ascii canonical encoding handles quotes, backslash, DEL and surrogate pairs',
    () {
      final text = ascii.decode(
        encodeExactPlanCanonical({'value': 'A"\\😊\u007f', 'revision': 1}),
      );
      expect(text, r'{"revision":1,"value":"A\"\\\ud83d\ude0a\u007f"}');
      for (final value in [
        'bad\nline',
        'bad\u200bzero',
        'bad\u00a0nbsp',
        'x' * 121,
        '😀' * 101,
      ]) {
        final altered = planMap..['value'] = value;
        expect(
          () => parse(
            input: envelope(
              plan: encodeExactPlanCanonical(altered.cast<String, Object>()),
            ),
          ),
          throwsA(failure(ExactPlanFailureKind.shape)),
        );
      }
    },
  );

  test(
    'tamper plan/payload digest, pairing-domain substitution and exact bound fields rejected',
    () {
      final modified = Uint8List.fromList(planBytes)..[5] ^= 1;
      expect(
        () => parse(
          input: envelope(
            plan: modified,
            planDigest: vector['plan_sha256'] as String,
          ),
        ),
        throwsA(failure(ExactPlanFailureKind.digest)),
      );
      expect(
        () => parse(input: envelope(payloadDigest: 'a' * 64)),
        throwsA(failure(ExactPlanFailureKind.digest)),
      );
      expect(
        () => parse(
          input: envelope(
            payload: [
              ...ascii.encode('Assistessa/Familiar/Pairing/v1\u0000'),
              ...encodeExactPlanCanonical(payloadMap.cast<String, Object>()),
            ],
          ),
        ),
        throwsA(failure(ExactPlanFailureKind.encoding)),
      );
      final changes = <String, Object>{
        'actor_id': 'foreign',
        'capability': 'chat.converse',
        'challenge_id': 'mac_${'F' * 43}',
        'chat_id': 8,
        'core_binding_sha256': 'c' * 64,
        'device_id': 'mdv_${'X' * 16}',
        'expires_at': 10089,
        'generation': 4,
        'grant_id': 'mag_${'F' * 22}',
        'key_fingerprint': 'c' * 64,
        'plan_sha256': 'd' * 64,
        'session_id': 'mss_${'F' * 16}',
      };
      for (final entry in changes.entries) {
        final altered = payloadMap..[entry.key] = entry.value;
        expect(
          () => parse(input: envelope(payload: payloadOf(altered))),
          throwsA(failure(ExactPlanFailureKind.scope)),
          reason: entry.key,
        );
      }
      final raw = ascii.decode(payloadBytes);
      final duplicate = ascii.encode(
        '${raw.substring(0, raw.length - 1)},"actor_id":"owner-local"}',
      );
      expect(
        () => parse(input: envelope(payload: duplicate)),
        throwsA(failure(ExactPlanFailureKind.encoding)),
      );
    },
  );

  test(
    'independent grant, owner, session, generation, fingerprint, exact plan revision and time required',
    () {
      for (final expected in [
        scope(read: false),
        scope(action: false),
        scope(actor: 'other'),
        scope(chat: 8),
        scope(deviceId: 'mdv_${'Z' * 16}'),
        scope(sessionId: 'mss_${'Z' * 16}'),
        scope(grantId: 'mag_${'Z' * 22}'),
        scope(generation: 4),
        scope(keyFingerprint: 'f' * 64),
        scope(coreBinding: 'f' * 64),
        scope(expectedPlanId: 'mpl_${'Z' * 22}'),
      ]) {
        expect(
          () => parse(expected: expected),
          throwsA(failure(ExactPlanFailureKind.scope)),
        );
      }
      expect(
        () => parse(expected: scope(revision: 1)),
        throwsA(failure(ExactPlanFailureKind.stale)),
      );
      expect(
        () => parse(now: 10090),
        throwsA(failure(ExactPlanFailureKind.expired)),
      );
      expect(
        () => parse(now: 9999),
        throwsA(failure(ExactPlanFailureKind.scope)),
      ); // >90s TTL
      expect(
        () => parse(expected: scope(sessionExpiry: 10089)),
        throwsA(failure(ExactPlanFailureKind.scope)),
      );
      expect(
        () => parse(expected: scope(sessionExpiry: 9999)),
        throwsA(failure(ExactPlanFailureKind.expired)),
      );
      expect(
        () => parse(input: envelope(challengeId: 'mac_${'C' * 42}\n')),
        throwsA(failure(ExactPlanFailureKind.shape)),
      );
    },
  );

  test(
    'local ledger exact digest choice and replay; no Core receipt or execution authority',
    () {
      final review = parse(), ledger = ExactPlanLabLedger();
      ledger.register(review, nowUnix: fixtureNow);
      expect(
        () => ledger.select(
          review,
          choice: ExactPlanChoice.approve,
          displayedChallengeId: review.challengeId,
          displayedPlanDigest: '00' * 32,
          displayedPayloadDigest: review.payloadDigest,
          nowUnix: fixtureNow,
        ),
        throwsA(failure(ExactPlanFailureKind.mismatch)),
      );
      expect(
        () => ledger.register(review, nowUnix: fixtureNow),
        throwsA(failure(ExactPlanFailureKind.replay)),
      );
      final separateLedger = ExactPlanLabLedger();
      separateLedger.register(review, nowUnix: fixtureNow);
      final selection = separateLedger.select(
        review,
        choice: ExactPlanChoice.approve,
        displayedChallengeId: review.challengeId,
        displayedPlanDigest: review.planDigest,
        displayedPayloadDigest: review.payloadDigest,
        nowUnix: fixtureNow,
      );
      expect(selection.choice, ExactPlanChoice.approve);
      expect(selection.planDigest, review.planDigest);
      expect(
        () => separateLedger.register(review, nowUnix: fixtureNow),
        throwsA(failure(ExactPlanFailureKind.replay)),
      );
      expect(
        () => separateLedger.select(
          review,
          choice: ExactPlanChoice.reject,
          displayedChallengeId: review.challengeId,
          displayedPlanDigest: review.planDigest,
          displayedPayloadDigest: review.payloadDigest,
          nowUnix: fixtureNow,
        ),
        throwsA(failure(ExactPlanFailureKind.replay)),
      );
    },
  );

  test(
    'higher revision invalidates stale review; same context cannot change challenge; terminal observed expiry',
    () {
      final ledger = ExactPlanLabLedger(), old = parse();
      ledger.register(old, nowUnix: fixtureNow);
      final nextPlan = encodeExactPlanCanonical(
        (planMap..['revision'] = 3).cast<String, Object>(),
      );
      final nextChallenge = 'mac_${'F' * 43}';
      final nextPayload = payloadOf(
        payloadMap
          ..['plan_sha256'] = sha256.convert(nextPlan).toString()
          ..['challenge_id'] = nextChallenge,
      );
      final next = parse(
        input: envelope(
          plan: nextPlan,
          payload: nextPayload,
          challengeId: nextChallenge,
        ),
        expected: scope(revision: 3),
      );
      ledger.register(next, nowUnix: fixtureNow);
      expect(
        () => ledger.select(
          old,
          choice: ExactPlanChoice.approve,
          displayedChallengeId: old.challengeId,
          displayedPlanDigest: old.planDigest,
          displayedPayloadDigest: old.payloadDigest,
          nowUnix: fixtureNow,
        ),
        throwsA(failure(ExactPlanFailureKind.stale)),
      );
      final changedChallenge = 'mac_${'G' * 43}';
      final changedPayload = payloadOf(
        payloadMap
          ..['plan_sha256'] = next.planDigest
          ..['challenge_id'] = changedChallenge,
      );
      final changed = parse(
        input: envelope(
          plan: nextPlan,
          payload: changedPayload,
          challengeId: changedChallenge,
        ),
        expected: scope(revision: 3),
      );
      expect(
        () => ledger.register(changed, nowUnix: fixtureNow),
        throwsA(failure(ExactPlanFailureKind.mismatch)),
      );
      expect(
        () => ledger.select(
          next,
          choice: ExactPlanChoice.reject,
          displayedChallengeId: next.challengeId,
          displayedPlanDigest: next.planDigest,
          displayedPayloadDigest: next.payloadDigest,
          nowUnix: 10090,
        ),
        throwsA(failure(ExactPlanFailureKind.expired)),
      );
      expect(
        () => ledger.register(next, nowUnix: fixtureNow),
        throwsA(failure(ExactPlanFailureKind.replay)),
      );
    },
  );

  test(
    'review timer terminal across wall clock rollback; route disposal invalidates pending',
    () async {
      final ledger = ExactPlanLabLedger(), review = parse();
      final bloc = ExactPlanReviewBloc(review, ledger, clock: () => 10089);
      expect(bloc.state.status, ExactPlanReviewStatus.pending);
      await bloc.stream
          .firstWhere((state) => state.status == ExactPlanReviewStatus.expired)
          .timeout(const Duration(seconds: 3));
      expect(bloc.state.status, ExactPlanReviewStatus.expired);
      await bloc.close();
      expect(
        () => ledger.register(review, nowUnix: fixtureNow),
        throwsA(failure(ExactPlanFailureKind.replay)),
      );
      final freshLedger = ExactPlanLabLedger();
      final fresh = ExactPlanReviewBloc(
        review,
        freshLedger,
        clock: () => fixtureNow,
      );
      await fresh.close();
      expect(
        () => freshLedger.register(review, nowUnix: fixtureNow),
        throwsA(failure(ExactPlanFailureKind.replay)),
      );
    },
  );
  test(
    'valid non-ASCII supplementary code points remain exact without normalization',
    () {
      const value = 'Café e\u0301 😀';
      final changedPlan = encodeExactPlanCanonical(
        (planMap..['value'] = value).cast<String, Object>(),
      );
      final changedPayload = payloadOf(
        payloadMap..['plan_sha256'] = sha256.convert(changedPlan).toString(),
      );
      final review = parse(
        input: envelope(plan: changedPlan, payload: changedPayload),
      );
      expect(review.plan.value, value);
      expect(
        review.canonicalPlanText,
        contains(r'Caf\u00e9 e\u0301 \ud83d\ude00'),
      );
      final alternate = ascii.encode(
        review.canonicalPlanText.replaceFirst(r'\u00e9', r'\u00E9'),
      );
      expect(
        () => parse(input: envelope(plan: alternate)),
        throwsA(failure(ExactPlanFailureKind.encoding)),
      );
    },
  );

  test(
    'review ledger rejects impossible clock and changed review digest is terminal',
    () async {
      final ledger = ExactPlanLabLedger(), review = parse();
      expect(
        () => ledger.register(review, nowUnix: 0),
        throwsA(failure(ExactPlanFailureKind.expired)),
      );
      expect(
        () => ledger.register(review, nowUnix: 9999),
        throwsA(failure(ExactPlanFailureKind.scope)),
      );
      final bloc = ExactPlanReviewBloc(review, ledger, clock: () => fixtureNow);
      final failed = bloc.stream.firstWhere(
        (state) => state.status == ExactPlanReviewStatus.failed,
      );
      bloc.add(
        ExactPlanChoiceSelected(
          choice: ExactPlanChoice.approve,
          challengeId: review.challengeId,
          planDigest: '0' * 64,
          payloadDigest: review.payloadDigest,
        ),
      );
      expect((await failed).localChoice, isNull);
      bloc.add(
        ExactPlanChoiceSelected(
          choice: ExactPlanChoice.approve,
          challengeId: review.challengeId,
          planDigest: review.planDigest,
          payloadDigest: review.payloadDigest,
        ),
      );
      await pumpEventQueue();
      expect(bloc.state.status, ExactPlanReviewStatus.failed);
      expect(bloc.state.localChoice, isNull);
      await bloc.close();
      expect(
        () => ledger.register(review, nowUnix: fixtureNow),
        throwsA(failure(ExactPlanFailureKind.replay)),
      );
    },
  );
}
