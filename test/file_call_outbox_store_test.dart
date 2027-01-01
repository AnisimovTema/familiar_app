import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:familiar/features/incoming_call/data/file_call_outbox_store.dart';
import 'package:familiar/features/incoming_call/domain/call_decision_outbox.dart';
import 'package:familiar/features/incoming_call/domain/incoming_call_review.dart';
import 'package:flutter_test/flutter_test.dart';

import 'call_decision_outbox_test.dart'
    show Authority, Transport, ReceiptEvidence, handoff, scope, offer;

class DirectoryAuthority implements OutboxDirectoryAuthority {
  DirectoryAuthority(this.path, this.ns);
  final String path;
  final CallOutboxNamespace ns;
  final Object initProof = Object();
  bool enabled = true;
  @override
  VerifiedOutboxDirectory? verifyDirectory(
    CallOutboxNamespace exactNamespace,
  ) => enabled ? VerifiedOutboxDirectory(path, ns) : null;
  @override
  VerifiedOutboxDirectory? verifyFreshInitialization(
    Object evidence,
    CallOutboxNamespace exactNamespace,
  ) => enabled && identical(evidence, initProof)
      ? VerifiedOutboxDirectory(path, ns)
      : null;
}

final ns = CallOutboxNamespace('d', 'i', 'a' * 64);

class Fixture {
  Fixture() {
    dir = Directory.systemTemp.createTempSync('familiar-outbox-');
    path = dir.resolveSymbolicLinksSync();
    authority = DirectoryAuthority(path, ns);
  }
  late final Directory dir;
  late final String path;
  late final DirectoryAuthority authority;
  FileCallOutboxStore store() => FileCallOutboxStore(authority);
  File file(String name) => File('$path/$name');
  File get ledger => file(FileCallOutboxStore.ledgerName);
  void cleanup() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

CallIntent intent([
  String id = '0123456789abcdef0123456789abcdef',
  CallIntentStatus status = CallIntentStatus.prepared,
  String? receipt,
]) => CallIntent(
  id: id,
  scope: scope(),
  offer: offer(),
  snapshotRevision: 1,
  choice: CallReviewChoice.accept,
  status: status,
  receiptId: receipt,
);
void main() {
  test('explicit fresh bootstrap only; unauthorized/missing ledger no silent empty', () {
    final f = Fixture();
    addTearDown(f.cleanup);
    final a = f.store();
    expect(a.acquireExclusive(ns), isNull);
    expect(f.dir.listSync(), isEmpty);
    expect(a.initializeEmpty(Object(), ns), false);
    expect(f.dir.listSync(), isEmpty);
    expect(a.initializeEmpty(f.authority.initProof, ns), true);
    expect(a.initializeEmpty(f.authority.initProof, ns), false);
    final lease = a.acquireExclusive(ns)!;
    expect(a.load(lease)!.revision, 0);
    expect(a.load(lease)!.entries, isEmpty);
    expect(a.close(), true);
    f.ledger.deleteSync();
    expect(a.acquireExclusive(ns), isNull);
    expect(a.initializeEmpty(f.authority.initProof, ns), false);
    expect(f.ledger.existsSync(), false);
  });
  test('exclusive same-process guard, stale CAS, no deletion/overwrite/no-op, restart exact', () {
    final f = Fixture();
    addTearDown(f.cleanup);
    final a = f.store(), b = f.store();
    expect(a.initializeEmpty(f.authority.initProof, ns), true);
    final lease = a.acquireExclusive(ns)!;
    expect(b.acquireExclusive(ns), isNull);
    expect(a.compareAndSwap(lease, 0, [intent()]), true);
    final prepared = f.ledger.readAsBytesSync();
    expect(a.compareAndSwap(lease, 0, [intent()]), false);
    expect(a.compareAndSwap(lease, 1, []), false);
    expect(a.compareAndSwap(lease, 1, [intent()]), false);
    expect(f.ledger.readAsBytesSync(), prepared);
    expect(
      a.compareAndSwap(lease, 1, [
        intent('0123456789abcdef0123456789abcdef', CallIntentStatus.uncertain),
      ]),
      true,
    );
    final uncertain = f.ledger.readAsBytesSync();
    expect(
      a.compareAndSwap(lease, 2, [
        intent(
          '0123456789abcdef0123456789abcdef',
          CallIntentStatus.cancelledLocally,
        ),
      ]),
      false,
    );
    expect(f.ledger.readAsBytesSync(), uncertain);
    expect(a.close(), true);
    final stop = b.acquireExclusive(ns)!;
    expect(b.load(stop)!.entries.single.status, CallIntentStatus.uncertain);
    expect(a.load(lease), isNull);
    expect(
      b.compareAndSwap(stop, 2, [
        intent(
          '0123456789abcdef0123456789abcdef',
          CallIntentStatus.recordedByCore,
          'receipt',
        ),
      ]),
      true,
    );
    expect(b.close(), true);
    final c = f.store(), newLease = c.acquireExclusive(ns)!;
    expect(c.load(newLease)!.entries.single.receiptId, 'receipt');
    expect(c.close(), true);
  });
  test('namespace mismatch, authority revocation and nonprivate/symlink path fail closed', () {
    final f = Fixture();
    addTearDown(f.cleanup);
    final a = f.store();
    expect(a.initializeEmpty(f.authority.initProof, ns), true);
    expect(
      a.acquireExclusive(CallOutboxNamespace('other', 'i', 'a' * 64)),
      isNull,
    );
    final lease = a.acquireExclusive(ns)!;
    f.authority.enabled = false;
    expect(a.load(lease), isNull);
    expect(a.compareAndSwap(lease, 0, [intent()]), false);
    expect(a.close(), true);
    f.authority.enabled = true;
    final other = Fixture();
    addTearDown(other.cleanup);
    final link = Link('${other.path}/alias');
    link.createSync(f.path);
    final bad = FileCallOutboxStore(DirectoryAuthority(link.path, ns));
    expect(bad.acquireExclusive(ns), isNull);
  });
  test('corrupt/noncanonical/duplicate key/oversized ledger and stale temp preserved', () {
    final f = Fixture();
    addTearDown(f.cleanup);
    final a = f.store();
    expect(a.initializeEmpty(f.authority.initProof, ns), true);
    final original = f.ledger.readAsBytesSync(), raw = utf8.decode(original);
    for (final bad in <List<int>>[
      utf8.encode('{'),
      utf8.encode(' $raw'),
      utf8.encode(
        raw.replaceFirst('"revision":0', '"revision":0,"revision":0'),
      ),
      utf8.encode(raw.replaceFirst('"device":"d"', '"device":"other"')),
      List.filled(FileCallOutboxStore.maxBytes + 1, 65),
      [255],
    ]) {
      f.ledger.writeAsBytesSync(bad, flush: true);
      expect(a.acquireExclusive(ns), isNull);
      expect(f.ledger.readAsBytesSync(), bad);
      expect(f.file(FileCallOutboxStore.guardName).existsSync(), false);
    }
    f.ledger.writeAsBytesSync(original, flush: true);
    final partial = f.file(
      '${FileCallOutboxStore.ledgerName}.tmp-0123456789abcdef0123456789abcdef',
    );
    partial.writeAsStringSync('{partial', flush: true);
    expect(a.acquireExclusive(ns), isNull);
    expect(partial.readAsStringSync(), '{partial');
    expect(f.ledger.readAsBytesSync(), original);
  });
  test('stable persisted uncertainty and restart auth-floor with actual filesystem', () async {
    final f = Fixture();
    addTearDown(f.cleanup);
    final store = f.store();
    expect(store.initializeEmpty(f.authority.initProof, ns), true);
    final a = Authority(), t = Transport();
    final b = CallDecisionOutbox(
      authority: a,
      store: store,
      transport: t,
      enabled: true,
    );
    final old = a.s!;
    final h = await handoff(a);
    final i = b.stage(h)!;
    t.fail = true;
    expect(await b.submit(i), false);
    expect(b.currentIntent!.status, CallIntentStatus.uncertain);
    final id = i.id;
    b.dispose();
    expect(store.close(), true);
    final next = f.store();
    final recovered = CallDecisionOutbox(
      authority: a,
      store: next,
      transport: t,
      enabled: true,
    );
    final u = recovered.currentIntent!;
    expect(u.id, id);
    expect(u.status, CallIntentStatus.uncertain);
    a.s = null;
    a.receipt = ReceiptEvidence.exact(u, CallReceiptResolution.notApplied);
    t.evidence = a.receipt;
    expect(await recovered.reconcile(u), true);
    a.s = old;
    expect(recovered.stage(await handoff(a, offer(1, 80, 'other'))), isNull);
    a.s = scope(2);
    expect(recovered.stage(await handoff(a, offer(1, 80, 'other'))), isNotNull);
    expect(t.submits, 1);
    recovered.dispose();
    expect(next.close(), true);
  });
  test(
    'separate process lock and abrupt owner exit preserve stale guard',
    () async {
      final dart = Platform.environment['FAMILIAR_OUTBOX_TEST_DART'];
      expect(dart, isNotNull, reason: 'explicit local SDK executable required');
      expect(File(dart!).existsSync(), true);
      final f = Fixture();
      addTearDown(f.cleanup);
      final a = f.store();
      expect(a.initializeEmpty(f.authority.initProof, ns), true);
      final lease = a.acquireExclusive(ns)!;
      Future<ProcessResult> claim() => Process.run(dart, [
        'tool/file_outbox_lock_probe.dart',
        f.path,
        'claim',
      ], workingDirectory: Directory.current.path);
      final denied = await claim();
      expect(denied.exitCode, 0);
      expect(denied.stdout, 'BLOCKED\n');
      expect(a.compareAndSwap(lease, 0, [intent()]), true);
      expect(a.close(), true);
      final later = await claim();
      expect(later.exitCode, 0);
      expect(later.stdout, 'ACQUIRED\n');
      final child = await Process.start(dart, [
        'tool/file_outbox_lock_probe.dart',
        f.path,
        'hold',
      ], workingDirectory: Directory.current.path);
      addTearDown(() {
        child.kill(ProcessSignal.sigkill);
      });
      final line = await child.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first
          .timeout(const Duration(seconds: 10));
      expect(line, 'ACQUIRED');
      expect(a.acquireExclusive(ns), isNull);
      expect(child.kill(ProcessSignal.sigkill), true);
      await child.exitCode;
      final guard = f.file(FileCallOutboxStore.guardName);
      expect(guard.existsSync(), true);
      final bytes = guard.readAsBytesSync();
      final ledger = f.ledger.readAsBytesSync();
      expect(a.acquireExclusive(ns), isNull);
      expect(guard.readAsBytesSync(), bytes);
      expect(f.ledger.readAsBytesSync(), ledger);
      expect(a.initializeEmpty(f.authority.initProof, ns), false);
    },
  );
  test(
    'actual same-process different isolate cannot acquire or write while held',
    () async {
      final f = Fixture();
      addTearDown(f.cleanup);
      final a = f.store();
      expect(a.initializeEmpty(f.authority.initProof, ns), true);
      final lease = a.acquireExclusive(ns)!;
      final path = f.path;
      Future<bool> claim() => Isolate.run(() {
        final n = CallOutboxNamespace('d', 'i', 'a' * 64);
        final b = FileCallOutboxStore(DirectoryAuthority(path, n));
        final got = b.acquireExclusive(n);
        if (got != null) b.close();
        return got != null;
      });
      expect(await claim(), false);
      expect(a.compareAndSwap(lease, 0, [intent()]), true);
      expect(a.close(), true);
      expect(await claim(), true);
    },
  );
  test('identity mutation, terminal receipt replacement and schema revision corruption fail closed', () {
    final f = Fixture();
    addTearDown(f.cleanup);
    final a = f.store();
    expect(a.initializeEmpty(f.authority.initProof, ns), true);
    final lease = a.acquireExclusive(ns)!;
    final p = intent();
    expect(a.compareAndSwap(lease, 0, [p]), true);
    final bytes = f.ledger.readAsBytesSync();
    final wrong = CallIntent(
      id: p.id,
      scope: p.scope,
      offer: p.offer,
      snapshotRevision: p.snapshotRevision,
      choice: CallReviewChoice.decline,
      status: CallIntentStatus.uncertain,
    );
    expect(a.compareAndSwap(lease, 1, [wrong]), false);
    expect(f.ledger.readAsBytesSync(), bytes);
    final u = intent(p.id, CallIntentStatus.uncertain);
    expect(a.compareAndSwap(lease, 1, [u]), true);
    final done = intent(p.id, CallIntentStatus.recordedByCore, 'receipt');
    expect(a.compareAndSwap(lease, 2, [done]), true);
    final terminal = f.ledger.readAsBytesSync();
    expect(
      a.compareAndSwap(lease, 3, [
        intent(p.id, CallIntentStatus.recordedByCore, 'other'),
      ]),
      false,
    );
    expect(f.ledger.readAsBytesSync(), terminal);
    expect(a.close(), true);
    final bad = utf8.encode(
      utf8.decode(terminal).replaceFirst('"revision":3', '"revision":4'),
    );
    f.ledger.writeAsBytesSync(bad, flush: true);
    expect(a.acquireExclusive(ns), isNull);
    expect(f.ledger.readAsBytesSync(), bad);
  });
  test('direct CAS rejects same-epoch session/deadline replacement; exact binding and higher epoch pass', () {
    final f = Fixture();
    addTearDown(f.cleanup);
    final a = f.store();
    expect(a.initializeEmpty(f.authority.initProof, ns), true);
    final lease = a.acquireExclusive(ns)!;
    final p = intent();
    expect(a.compareAndSwap(lease, 0, [p]), true);
    expect(
      a.compareAndSwap(lease, 1, [intent(p.id, CallIntentStatus.uncertain)]),
      true,
    );
    final done = intent(p.id, CallIntentStatus.recordedByCore, 'receipt');
    expect(a.compareAndSwap(lease, 2, [done]), true);
    final terminal = f.ledger.readAsBytesSync();
    CallIntent next(CallReviewScope binding, [String id = '1']) => CallIntent(
      id: id * 32,
      scope: binding,
      offer: offer(1, 80, 'invite-$id', 'call-$id'),
      snapshotRevision: 2,
      choice: CallReviewChoice.accept,
      status: CallIntentStatus.prepared,
    );
    final otherSession = CallReviewScope(
      device: 'd',
      session: 'other',
      installation: 'i',
      coreDigest: 'a' * 64,
      authEpoch: 1,
      deadline: 100,
    );
    expect(a.compareAndSwap(lease, 3, [done, next(otherSession)]), false);
    expect(a.compareAndSwap(lease, 3, [done, next(scope(1, 101))]), false);
    expect(f.ledger.readAsBytesSync(), terminal);
    final same = next(scope());
    expect(a.compareAndSwap(lease, 3, [done, same]), true);
    // Uncertain remains unresolved; a higher epoch must not displace it.
    final u = CallIntent(
      id: same.id,
      scope: same.scope,
      offer: same.offer,
      snapshotRevision: same.snapshotRevision,
      choice: same.choice,
      status: CallIntentStatus.uncertain,
    );
    expect(a.compareAndSwap(lease, 4, [done, u]), true);
    expect(a.compareAndSwap(lease, 5, [done, u, next(scope(2), '2')]), false);
    final receipt = CallIntent(
      id: u.id,
      scope: u.scope,
      offer: u.offer,
      snapshotRevision: u.snapshotRevision,
      choice: u.choice,
      status: CallIntentStatus.notAppliedByCore,
      receiptId: 'receipt2',
    );
    expect(a.compareAndSwap(lease, 5, [done, receipt]), true);
    expect(
      a.compareAndSwap(lease, 6, [done, receipt, next(scope(2), '2')]),
      true,
    );
    expect(a.close(), true);
    final b = f.store(), reopened = b.acquireExclusive(ns)!;
    expect(b.load(reopened)!.entries.last.scope.authEpoch, 2);
    expect(b.close(), true);
  });
  test('canonical decode rejects same-epoch session/deadline replacement and preserves bytes', () {
    final f = Fixture();
    addTearDown(f.cleanup);
    final a = f.store();
    expect(a.initializeEmpty(f.authority.initProof, ns), true);
    final lease = a.acquireExclusive(ns)!;
    final p = intent();
    expect(a.compareAndSwap(lease, 0, [p]), true);
    expect(
      a.compareAndSwap(lease, 1, [intent(p.id, CallIntentStatus.uncertain)]),
      true,
    );
    final done = intent(p.id, CallIntentStatus.recordedByCore, 'receipt');
    expect(a.compareAndSwap(lease, 2, [done]), true);
    final same = CallIntent(
      id: '1' * 32,
      scope: scope(),
      offer: offer(1, 80, 'other', 'other-call'),
      snapshotRevision: 2,
      choice: CallReviewChoice.accept,
      status: CallIntentStatus.prepared,
    );
    expect(a.compareAndSwap(lease, 3, [done, same]), true);
    expect(a.close(), true);
    final good = f.ledger.readAsBytesSync();
    final valid = a.acquireExclusive(ns)!;
    expect(a.load(valid)!.entries.length, 2);
    expect(a.close(), true);
    for (final field in ['session', 'deadline']) {
      final json = jsonDecode(utf8.decode(good)) as Map<String, dynamic>;
      final record = (json['entries'] as List).last as Map<String, dynamic>;
      (record['scope'] as Map<String, dynamic>)[field] = field == 'session'
          ? 'different'
          : 101;
      final bad = utf8.encode(jsonEncode(json));
      f.ledger.writeAsBytesSync(bad, flush: true);
      expect(a.acquireExclusive(ns), isNull);
      expect(f.ledger.readAsBytesSync(), bad);
    }
  });
  test('actual group-readable disposable directory is rejected without creating files', () {
    final f = Fixture();
    addTearDown(f.cleanup);
    expect(Process.runSync('/bin/chmod', ['0755', f.path]).exitCode, 0);
    try {
      final a = f.store();
      expect(a.initializeEmpty(f.authority.initProof, ns), false);
      expect(a.acquireExclusive(ns), isNull);
      expect(f.dir.listSync(), isEmpty);
    } finally {
      Process.runSync('/bin/chmod', ['0700', f.path]);
    }
  });
}
