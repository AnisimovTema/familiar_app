import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../domain/call_decision_outbox.dart';
import '../domain/incoming_call_review.dart';

/// The host, not the caller, validates that this canonical directory is the
/// dedicated private app-owned namespace. No real mobile host is mounted.
final class VerifiedOutboxDirectory {
  const VerifiedOutboxDirectory(this.canonicalPath, this.namespace);
  final String canonicalPath;
  final CallOutboxNamespace namespace;
}

abstract interface class OutboxDirectoryAuthority {
  VerifiedOutboxDirectory? verifyDirectory(CallOutboxNamespace exactNamespace);

  /// Separate authorized fresh empty-directory bootstrap. Never inferred from
  /// a missing ledger or offered as automatic recovery.
  VerifiedOutboxDirectory? verifyFreshInitialization(
    Object evidence,
    CallOutboxNamespace exactNamespace,
  );
}

final class _FileLease {
  _FileLease(this.path, this.namespace, this.nonce, this.lock);
  final String path, nonce;
  final CallOutboxNamespace namespace;
  final RandomAccessFile lock;
}

/// Standalone local POSIX filesystem adapter, currently test-only Mac/Linux.
/// Atomic same-directory rename and flushed file data, not directory-fsync or
/// power-loss/tamper-proof durability. Exclusive guard survives a crash and
/// FAILS CLOSED; no stale guard/temp removal or automatic recovery.
final class FileCallOutboxStore implements CallOutboxStore {
  FileCallOutboxStore(this._authority);
  final OutboxDirectoryAuthority _authority;
  _FileLease? _lease;
  bool _busy = false;
  static const ledgerName = 'call-decision-outbox-v1.json';
  static const lockName = 'call-decision-outbox-v1.lock';
  static const guardName = 'call-decision-outbox-v1.owner';
  static const _schema = 'familiar.call-outbox.v1';
  static const maxBytes = 128 * 1024;
  static const _maxInt = 9007199254740991;
  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  static final _noncePattern = RegExp(r'^[a-f0-9]{32}$');
  static final _digest = RegExp(r'^[a-f0-9]{64}$');
  static const _baseNames = {ledgerName, lockName};
  static const _heldNames = {ledgerName, lockName, guardName};
  bool get _supported => Platform.isMacOS || Platform.isLinux;
  bool _sameNamespace(CallOutboxNamespace a, CallOutboxNamespace b) =>
      a.device == b.device &&
      a.installation == b.installation &&
      a.coreDigest == b.coreDigest;
  bool _validNamespace(CallOutboxNamespace n) =>
      _id.hasMatch(n.device) &&
      _id.hasMatch(n.installation) &&
      _digest.hasMatch(n.coreDigest);
  bool _safeDirectory(String p) {
    if (!_supported || !p.startsWith('/') || p == '/' || p.endsWith('/')) {
      return false;
    }
    try {
      final d = Directory(p);
      return FileSystemEntity.typeSync(p, followLinks: false) ==
              FileSystemEntityType.directory &&
          d.resolveSymbolicLinksSync() == p &&
          (d.statSync().mode & 0x3f) == 0;
    } catch (_) {
      return false;
    }
  }

  VerifiedOutboxDirectory? _verified(CallOutboxNamespace n) {
    if (!_validNamespace(n)) return null;
    try {
      final v = _authority.verifyDirectory(n);
      return v != null &&
              _sameNamespace(v.namespace, n) &&
              _safeDirectory(v.canonicalPath)
          ? v
          : null;
    } catch (_) {
      return null;
    }
  }

  String _p(String base, String name) => '$base/$name';
  bool _regular(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false) ==
      FileSystemEntityType.file;
  bool _names(String p, Set<String> exact) {
    if (!_safeDirectory(p)) return false;
    final entries = Directory(p).listSync(followLinks: false);
    if (entries.length != exact.length) return false;
    return entries.every(
      (x) => exact.contains(x.path.substring(p.length + 1)) && _regular(x.path),
    );
  }

  String _nonce() {
    final r = Random.secure();
    return List.generate(
      16,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  Uint8List? _read(String path, int max) {
    if (!_regular(path)) return null;
    RandomAccessFile? f;
    try {
      f = File(path).openSync();
      final n = f.lengthSync();
      if (n < 0 || n > max) return null;
      final bytes = f.readSync(n + 1);
      return bytes.length == n && f.lengthSync() == n ? bytes : null;
    } catch (_) {
      return null;
    } finally {
      try {
        f?.closeSync();
      } catch (_) {}
    }
  }

  bool _sameBytes(List<int> a, List<int> b) =>
      a.length == b.length &&
      Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);
  bool _guardMatches(_FileLease l) {
    final bytes = _read(_p(l.path, guardName), 32);
    return bytes != null && _sameBytes(bytes, ascii.encode(l.nonce));
  }

  bool _lockIntact(String p) =>
      _regular(_p(p, lockName)) && File(_p(p, lockName)).lengthSync() == 0;
  _FileLease? _acquire(
    String p,
    CallOutboxNamespace n, {
    required bool initializing,
  }) {
    final before = initializing ? {lockName} : _baseNames;
    if (!_names(p, before) || !_lockIntact(p)) return null;
    final nonce = _nonce(), guard = File(_p(p, guardName));
    // Exclusive create is also the intra-process/multi-isolate fence. POSIX
    // advisory locks alone are process-associated and insufficient here.
    guard.createSync(exclusive: true);
    RandomAccessFile? writer, lock;
    try {
      writer = guard.openSync(mode: FileMode.write);
      writer.writeFromSync(ascii.encode(nonce));
      writer.flushSync();
      writer.closeSync();
      writer = null;
      lock = File(_p(p, lockName)).openSync(mode: FileMode.append);
      lock.lockSync(FileLock.exclusive);
      final lease = _FileLease(p, n, nonce, lock);
      final after = initializing ? {lockName, guardName} : _heldNames;
      if (!_names(p, after) || !_guardMatches(lease) || !_lockIntact(p)) {
        throw StateError('unavailable');
      }
      _lease = lease;
      return lease;
    } catch (_) {
      try {
        writer?.closeSync();
      } catch (_) {}
      try {
        lock?.closeSync();
      } catch (_) {}
      return null;
    }
    // A partially acquired guard is preserved, never automatically removed.
  }

  /// Explicit initialization with trusted fresh-directory evidence only.
  bool initializeEmpty(Object evidence, CallOutboxNamespace exactNamespace) {
    if (_busy || _lease != null) return false;
    _busy = true;
    try {
      final v = _verified(exactNamespace),
          approval = _authority.verifyFreshInitialization(
            evidence,
            exactNamespace,
          );
      if (v == null ||
          approval == null ||
          v.canonicalPath != approval.canonicalPath ||
          !_sameNamespace(v.namespace, approval.namespace) ||
          !_names(v.canonicalPath, {})) {
        return false;
      }
      File(_p(v.canonicalPath, lockName)).createSync(exclusive: true);
      final lease = _acquire(v.canonicalPath, v.namespace, initializing: true);
      if (lease == null) return false;
      final initial = CallOutboxLedger(0, []);
      final bytes = _encode(initial, v.namespace);
      if (bytes == null || !_writeAtomic(lease, bytes, null)) return false;
      return _release(lease);
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }

  @override
  Object? acquireExclusive(CallOutboxNamespace exactNamespace) {
    if (_busy || _lease != null) return null;
    _busy = true;
    try {
      final v = _verified(exactNamespace);
      if (v == null) return null;
      final lease = _acquire(v.canonicalPath, v.namespace, initializing: false);
      if (lease == null) return null;
      if (_load(lease) == null) {
        _release(lease);
        return null;
      }
      return lease;
    } catch (_) {
      return null;
    } finally {
      _busy = false;
    }
  }

  bool _owned(_FileLease l) {
    if (!identical(l, _lease)) return false;
    final verified = _verified(l.namespace);
    return verified != null &&
        verified.canonicalPath == l.path &&
        _guardMatches(l) &&
        _lockIntact(l.path);
  }

  CallOutboxLedger? _load(_FileLease l) {
    if (!_owned(l) || !_names(l.path, _heldNames)) return null;
    final data = _read(_p(l.path, ledgerName), maxBytes);
    return data == null ? null : _decode(data, l.namespace);
  }

  @override
  CallOutboxLedger? load(Object lease) {
    if (_busy || lease is! _FileLease || !identical(lease, _lease)) return null;
    _busy = true;
    try {
      return _load(lease);
    } catch (_) {
      return null;
    } finally {
      _busy = false;
    }
  }

  @override
  bool compareAndSwap(
    Object lease,
    int expectedRevision,
    List<CallIntent> entries,
  ) {
    if (_busy || lease is! _FileLease || !identical(lease, _lease)) {
      return false;
    }
    _busy = true;
    try {
      final old = _load(lease);
      if (old == null ||
          old.revision != expectedRevision ||
          expectedRevision >= _maxInt) {
        return false;
      }
      final next = CallOutboxLedger(expectedRevision + 1, entries);
      final oldBytes = _encode(old, lease.namespace),
          newBytes = _encode(next, lease.namespace);
      if (oldBytes == null || newBytes == null || !_transition(old, next)) {
        return false;
      }
      return _writeAtomic(lease, newBytes, oldBytes);
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }

  bool _writeAtomic(_FileLease l, Uint8List bytes, Uint8List? previous) {
    if (!_owned(l)) return false;
    final base = previous == null ? {lockName, guardName} : _heldNames;
    if (!_names(l.path, base)) return false;
    final tempfile = '$ledgerName.tmp-${_nonce()}',
        temp = File(_p(l.path, tempfile));
    temp.createSync(exclusive: true);
    RandomAccessFile? writer;
    try {
      writer = temp.openSync(mode: FileMode.write);
      writer.writeFromSync(bytes);
      writer.flushSync();
      writer.closeSync();
      writer = null;
      if (!_owned(l) || !_names(l.path, {...base, tempfile})) return false;
      if (previous != null) {
        final current = _read(_p(l.path, ledgerName), maxBytes);
        if (current == null || !_sameBytes(current, previous)) return false;
      }
      // Same-directory POSIX atomic replacement; file data flushed. Portable
      // Dart has no directory fsync here: power-loss rollback remains HOLD.
      temp.renameSync(_p(l.path, ledgerName));
      if (!_names(l.path, _heldNames) || !_owned(l)) return false;
      final after = _read(_p(l.path, ledgerName), maxBytes);
      return after != null &&
          _sameBytes(after, bytes) &&
          _decode(after, l.namespace) != null;
    } finally {
      try {
        writer?.closeSync();
      } catch (_) {}
    }
    // Leave partial temp/guard untouched on failure. Never choose a backup.
  }

  bool _release(_FileLease l) {
    if (!identical(l, _lease)) return false;
    bool closed = false;
    try {
      l.lock.unlockSync();
      l.lock.closeSync();
      closed = true;
    } catch (_) {
      try {
        l.lock.closeSync();
      } catch (_) {}
    }
    _lease = null;
    // Never delete a foreign, corrupt or missing guard. A stale guard blocks
    // future acquisition, including after an owner process crash.
    if (!closed || !_safeDirectory(l.path) || !_guardMatches(l)) return false;
    try {
      File(_p(l.path, guardName)).deleteSync();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Trusted host calls only after its old owner cannot dispatch. No implicit
  /// lease reset, forced unlock, stale guard cleanup or directory removal.
  bool close() {
    if (_busy) return false;
    final l = _lease;
    if (l == null) return true;
    _busy = true;
    try {
      return _release(l);
    } finally {
      _busy = false;
    }
  }

  bool _number(int n) => n >= 0 && n <= _maxInt;
  bool _scopeValid(CallReviewScope s, CallOutboxNamespace n) =>
      s.device == n.device &&
      s.installation == n.installation &&
      s.coreDigest == n.coreDigest &&
      _id.hasMatch(s.session) &&
      _number(s.authEpoch) &&
      _number(s.deadline);
  bool _intentValid(CallIntent i, CallOutboxNamespace n) {
    final receipt =
        i.status == CallIntentStatus.recordedByCore ||
        i.status == CallIntentStatus.rejectedByCore ||
        i.status == CallIntentStatus.notAppliedByCore;
    return _noncePattern.hasMatch(i.id) &&
        _scopeValid(i.scope, n) &&
        _id.hasMatch(i.offer.invitationId) &&
        _id.hasMatch(i.offer.callId) &&
        _number(i.offer.version) &&
        _number(i.offer.deadline) &&
        i.offer.deadline <= i.scope.deadline &&
        _number(i.snapshotRevision) &&
        (receipt
            ? i.receiptId != null && _id.hasMatch(i.receiptId!)
            : i.receiptId == null);
  }

  bool _validLedger(CallOutboxLedger l, CallOutboxNamespace n) {
    if (!_validNamespace(n) || !_number(l.revision) || l.entries.length > 128) {
      return false;
    }
    final ids = <String>{},
        receipts = <String>{},
        offers = <String, (String, int)>{};
    int active = 0, epoch = -1, expectedRevision = 0;
    CallReviewScope? epochBinding;
    for (final i in l.entries) {
      if (!_intentValid(i, n) ||
          !ids.add(i.id) ||
          (i.receiptId != null && !receipts.add(i.receiptId!))) {
        return false;
      }
      final old = offers[i.offer.invitationId];
      if (old != null &&
          (i.offer.callId != old.$1 || i.offer.version <= old.$2)) {
        return false;
      }
      expectedRevision += switch (i.status) {
        CallIntentStatus.prepared => 1,
        CallIntentStatus.uncertain || CallIntentStatus.cancelledLocally => 2,
        CallIntentStatus.recordedByCore ||
        CallIntentStatus.rejectedByCore ||
        CallIntentStatus.notAppliedByCore => 3,
      };
      if (i.scope.authEpoch < epoch) return false;
      if (i.scope.authEpoch == epoch) {
        final prior = epochBinding!;
        if (i.scope.device != prior.device ||
            i.scope.session != prior.session ||
            i.scope.installation != prior.installation ||
            i.scope.coreDigest != prior.coreDigest ||
            i.scope.deadline != prior.deadline) {
          return false;
        }
      } else {
        epoch = i.scope.authEpoch;
        epochBinding = i.scope;
      }
      offers[i.offer.invitationId] = (i.offer.callId, i.offer.version);
      if (i.unresolved) {
        active++;
        if (!identical(i, l.entries.last)) return false;
      }
    }
    // Append=1, prepared transition=2, verified receipt=3. No deletion,
    // revision-only writes or terminal changes are allowed by this schema.
    return active <= 1 && l.revision == expectedRevision;
  }

  Map<String, Object?> _namespaceMap(CallOutboxNamespace n) => {
    'device': n.device,
    'installation': n.installation,
    'core_digest': n.coreDigest,
  };
  Map<String, Object?> _identityMap(CallIntent i) => {
    'id': i.id,
    'scope': {
      'device': i.scope.device,
      'session': i.scope.session,
      'installation': i.scope.installation,
      'core_digest': i.scope.coreDigest,
      'auth_epoch': i.scope.authEpoch,
      'deadline': i.scope.deadline,
    },
    'offer': {
      'invitation_id': i.offer.invitationId,
      'call_id': i.offer.callId,
      'version': i.offer.version,
      'deadline': i.offer.deadline,
    },
    'snapshot_revision': i.snapshotRevision,
    'choice': i.choice.name,
  };
  Map<String, Object?> _recordMap(CallIntent i) => {
    ..._identityMap(i),
    'status': i.status.name,
    'receipt_id': i.receiptId,
  };
  Uint8List? _encode(CallOutboxLedger l, CallOutboxNamespace n) {
    if (!_validLedger(l, n)) return null;
    final bytes = utf8.encode(
      jsonEncode({
        'schema': _schema,
        'namespace': _namespaceMap(n),
        'revision': l.revision,
        'entries': l.entries.map(_recordMap).toList(),
      }),
    );
    return bytes.length <= maxBytes ? Uint8List.fromList(bytes) : null;
  }

  Map<String, Object?> _object(Object? value, Set<String> keys) {
    if (value is! Map<String, dynamic> ||
        value.length != keys.length ||
        !value.keys.every(keys.contains)) {
      throw const FormatException('invalid ledger');
    }
    return value.cast<String, Object?>();
  }

  String _str(Object? v) {
    if (v is! String) throw const FormatException('invalid ledger');
    return v;
  }

  int _int(Object? v) {
    if (v is! int || !_number(v)) throw const FormatException('invalid ledger');
    return v;
  }

  CallOutboxLedger? _decode(Uint8List bytes, CallOutboxNamespace n) {
    try {
      final root = _object(
        jsonDecode(utf8.decode(bytes, allowMalformed: false)),
        {'schema', 'namespace', 'revision', 'entries'},
      );
      if (root['schema'] != _schema) return null;
      final ns = _object(root['namespace'], {
        'device',
        'installation',
        'core_digest',
      });
      if (!_sameNamespace(
        CallOutboxNamespace(
          _str(ns['device']),
          _str(ns['installation']),
          _str(ns['core_digest']),
        ),
        n,
      )) {
        return null;
      }
      final raw = root['entries'];
      if (raw is! List || raw.length > 128) return null;
      final entries = <CallIntent>[];
      for (final v in raw) {
        final m = _object(v, {
              'id',
              'scope',
              'offer',
              'snapshot_revision',
              'choice',
              'status',
              'receipt_id',
            }),
            s = _object(m['scope'], {
              'device',
              'session',
              'installation',
              'core_digest',
              'auth_epoch',
              'deadline',
            }),
            o = _object(m['offer'], {
              'invitation_id',
              'call_id',
              'version',
              'deadline',
            });
        entries.add(
          CallIntent(
            id: _str(m['id']),
            scope: CallReviewScope(
              device: _str(s['device']),
              session: _str(s['session']),
              installation: _str(s['installation']),
              coreDigest: _str(s['core_digest']),
              authEpoch: _int(s['auth_epoch']),
              deadline: _int(s['deadline']),
            ),
            offer: IncomingCallOffer(
              invitationId: _str(o['invitation_id']),
              callId: _str(o['call_id']),
              version: _int(o['version']),
              deadline: _int(o['deadline']),
            ),
            snapshotRevision: _int(m['snapshot_revision']),
            choice: CallReviewChoice.values.byName(_str(m['choice'])),
            status: CallIntentStatus.values.byName(_str(m['status'])),
            receiptId: m['receipt_id'] == null ? null : _str(m['receipt_id']),
          ),
        );
      }
      final ledger = CallOutboxLedger(_int(root['revision']), entries),
          canonical = _encode(ledger, n);
      // Exact canonical re-encoding rejects duplicate keys, alternate forms,
      // unknown fields, whitespace, malformed UTF-8 and noncanonical numbers.
      return canonical != null && _sameBytes(canonical, bytes) ? ledger : null;
    } catch (_) {
      return null;
    }
  }

  bool _transition(CallOutboxLedger old, CallOutboxLedger next) {
    if (next.revision != old.revision + 1) return false;
    final a = old.entries, b = next.entries;
    bool same(CallIntent x, CallIntent y) =>
        jsonEncode(_recordMap(x)) == jsonEncode(_recordMap(y));
    if (b.length == a.length + 1) {
      return !a.any((i) => i.unresolved) &&
          b.last.status == CallIntentStatus.prepared &&
          Iterable<int>.generate(a.length).every((i) => same(a[i], b[i]));
    }
    if (b.length != a.length) return false;
    int changed = 0;
    for (var i = 0; i < a.length; i++) {
      if (same(a[i], b[i])) continue;
      changed++;
      if (changed > 1 ||
          jsonEncode(_identityMap(a[i])) != jsonEncode(_identityMap(b[i]))) {
        return false;
      }
      final before = a[i].status, after = b[i].status;
      if (before == CallIntentStatus.prepared &&
          (after == CallIntentStatus.uncertain ||
              after == CallIntentStatus.cancelledLocally)) {
        continue;
      }
      if (before == CallIntentStatus.uncertain &&
          (after == CallIntentStatus.recordedByCore ||
              after == CallIntentStatus.rejectedByCore ||
              after == CallIntentStatus.notAppliedByCore)) {
        continue;
      }
      return false;
    }
    return changed == 1;
  }
}
