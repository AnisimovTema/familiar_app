import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../domain/auth_repository.dart';

class _Draft implements PinDraft {
  _Draft(this.verifier);
  final List<int> verifier;
}

class _Record {
  List<int>? verifier;
  _Draft? draft;
  bool biometricEnabled = false;
  int failures = 0;
  DateTime? retryAt;
}

/// Volatile, demo-only PIN verifier. Random in-memory HMAC key; no plaintext,
/// file, SharedPreferences, real token or claim of production protection.
/// The real protected-storage implementation remains an explicit gate.
class DemoPinProtectionRepository implements PinProtectionRepository {
  DemoPinProtectionRepository({
    DateTime Function()? now,
    this.cooldown = const Duration(seconds: 30),
  }) : _now = now ?? DateTime.now,
       _key = List.generate(32, (_) => Random.secure().nextInt(256));

  final DateTime Function() _now;
  final Duration cooldown;
  final List<int> _key;
  final _records = <String, _Record>{};
  static const _attemptLimit = 5;

  @override
  bool get supportsRealSessions => false;

  _Record _record(AuthSession session) {
    if (!session.isDemo) {
      throw const AuthFailure(AuthIssue.protectionUnavailable);
    }
    return _records.putIfAbsent(session.id, _Record.new);
  }

  List<int> _verifyValue(AuthSession session, String pin) =>
      Hmac(sha256, _key).convert(utf8.encode('${session.id}:$pin')).bytes;

  bool _equal(List<int> first, List<int> second) {
    if (first.length != second.length) return false;
    var difference = 0;
    for (var index = 0; index < first.length; index++) {
      difference |= first[index] ^ second[index];
    }
    return difference == 0;
  }

  void _expireCooldown(_Record record) {
    final retry = record.retryAt;
    if (retry != null && !_now().isBefore(retry)) {
      record.retryAt = null;
      record.failures = 0;
    }
  }

  PinConfiguration _configuration(_Record record) {
    _expireCooldown(record);
    return PinConfiguration(
      hasPin: record.verifier != null,
      biometricEnabled: record.verifier != null && record.biometricEnabled,
      remainingAttempts: _attemptLimit - record.failures,
      retryAt: record.retryAt,
    );
  }

  @override
  Future<PinConfiguration> configuration(AuthSession session) async =>
      _configuration(_record(session));

  @override
  Future<PinDraft> begin(AuthSession session, String pin) async {
    final record = _record(session);
    if (!validAppPin(pin) || record.verifier != null) {
      throw const AuthFailure(AuthIssue.invalidPin);
    }
    return record.draft = _Draft(_verifyValue(session, pin));
  }

  @override
  Future<bool> confirm(AuthSession session, PinDraft draft, String pin) async {
    final record = _record(session);
    final current = record.draft;
    record.draft = null;
    if (current == null ||
        !identical(current, draft) ||
        record.verifier != null) {
      throw const AuthFailure(AuthIssue.failed);
    }
    if (!validAppPin(pin) ||
        !_equal(current.verifier, _verifyValue(session, pin))) {
      return false;
    }
    record.verifier = current.verifier;
    record.biometricEnabled = false;
    return true;
  }

  @override
  Future<void> discard(AuthSession session, PinDraft draft) async {
    final record = _record(session);
    if (identical(record.draft, draft)) record.draft = null;
  }

  @override
  Future<PinCheckResult> check(AuthSession session, String pin) async {
    final record = _record(session);
    _expireCooldown(record);
    if (record.retryAt != null) {
      return PinCheckResult(PinCheckStatus.lockedOut, _configuration(record));
    }
    final verifier = record.verifier;
    if (verifier == null) throw const AuthFailure(AuthIssue.failed);
    if (validAppPin(pin) && _equal(verifier, _verifyValue(session, pin))) {
      record.failures = 0;
      return PinCheckResult(PinCheckStatus.unlocked, _configuration(record));
    }
    record.failures++;
    if (record.failures >= _attemptLimit) {
      record.retryAt = _now().add(cooldown);
      return PinCheckResult(PinCheckStatus.lockedOut, _configuration(record));
    }
    return PinCheckResult(PinCheckStatus.wrong, _configuration(record));
  }

  @override
  Future<void> setBiometricEnabled(AuthSession session, bool enabled) async {
    final record = _record(session);
    if (enabled && record.verifier == null) {
      throw const AuthFailure(AuthIssue.failed);
    }
    record.biometricEnabled = enabled;
  }

  @override
  Future<void> reset(AuthSession session, VerifiedReauth grant) async {
    _record(session);
    if (!grant.matches(session)) {
      throw const AuthFailure(AuthIssue.invalidCredentials);
    }
    _records.remove(session.id);
  }

  @override
  Future<void> clear(AuthSession session) async {
    _record(session);
    _records.remove(session.id);
  }
}
