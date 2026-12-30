import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../domain/exact_plan.dart';

/// Creates only synthetic review material from independently known demo chat
/// identity. No credentials, real key material, signature, owner proof, API
/// or Core receipt. This is not a trusted production owner enrollment.
class DemoExactPlanFactory {
  DemoExactPlanFactory({int Function()? clock, Random? random})
    : _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch ~/ 1000),
      _random = random ?? Random.secure();
  final int Function() _clock;
  final Random _random;
  String _id(String prefix, int count) =>
      '$prefix${exactPlanBase64Url(List.generate(count, (_) => _random.nextInt(256)))}';

  ExactPlanReview create({required int fixtureChatId, required bool russian}) {
    final now = _clock();
    final device = _id('mdv_', 12),
        session = _id('mss_', 12),
        grant = _id('mag_', 16),
        planId = _id('mpl_', 16),
        challenge = _id('mac_', 32);
    final coreBinding = sha256
        .convert(ascii.encode('Familiar synthetic Core binding only'))
        .toString();
    final fakeFingerprint = sha256
        .convert(ascii.encode('No device key in this demo'))
        .toString();
    final scope = ExactPlanLabScope(
      actorId: 'owner-local',
      deviceId: device,
      generation: 1,
      chatId: fixtureChatId,
      sessionId: session,
      sessionExpiresAt: now + 120,
      grantId: grant,
      coreBindingDigest: coreBinding,
      keyFingerprint: fakeFingerprint,
      planId: planId,
      revision: 1,
      readGranted: true,
      actionGranted: true,
    );
    final planBytes = encodeExactPlanCanonical({
      'actor_id': scope.actorId,
      'chat_id': fixtureChatId,
      'core_binding_digest': coreBinding,
      'device_id': device,
      'generation': 1,
      'operation': 'fixture.record',
      'plan_id': planId,
      'revision': 1,
      'target': 'fixture_demo',
      'value': russian
          ? 'Демо: точное значение «пример»'
          : 'Demo: exact fixture value',
    });
    final planDigest = sha256.convert(planBytes).toString();
    final payload = [
      ...ascii.encode(exactPlanDomain),
      ...encodeExactPlanCanonical({
        'actor_id': scope.actorId,
        'capability': 'action.authorize',
        'challenge_id': challenge,
        'chat_id': fixtureChatId,
        'core_binding_sha256': coreBinding,
        'device_id': device,
        'expires_at': now + 90,
        'generation': 1,
        'grant_id': grant,
        'key_fingerprint': fakeFingerprint,
        'plan_sha256': planDigest,
        'session_id': session,
      }),
    ];
    return parseExactPlanReview(
      ExactPlanEnvelope(
        challengeId: challenge,
        expiresAt: now + 90,
        planCanonicalBase64: exactPlanBase64Url(planBytes),
        planDigest: planDigest,
        signingPayloadBase64: exactPlanBase64Url(payload),
        payloadDigest: sha256.convert(payload).toString(),
      ),
      scope,
      nowUnix: now,
    );
  }
}
