import 'dart:io';

import 'package:familiar/features/incoming_call/data/file_call_outbox_store.dart';
import 'package:familiar/features/incoming_call/domain/call_decision_outbox.dart';

class FixtureAuthority implements OutboxDirectoryAuthority {
  FixtureAuthority(this.path, this.namespace);
  final String path;
  final CallOutboxNamespace namespace;
  @override
  VerifiedOutboxDirectory? verifyDirectory(
    CallOutboxNamespace exactNamespace,
  ) => VerifiedOutboxDirectory(path, namespace);
  @override
  VerifiedOutboxDirectory? verifyFreshInitialization(
    Object evidence,
    CallOutboxNamespace exactNamespace,
  ) => null;
}

void main(List<String> args) {
  // This executable is only a disposable synthetic test child, never mounted.
  if (args.length != 2 || !(args[1] == 'claim' || args[1] == 'hold')) exit(2);
  final path = args[0], n = CallOutboxNamespace('d', 'i', 'a' * 64);
  final store = FileCallOutboxStore(FixtureAuthority(path, n));
  final lease = store.acquireExclusive(n);
  if (lease == null) {
    stdout.writeln('BLOCKED');
    return;
  }
  stdout.writeln('ACQUIRED');
  if (args[1] == 'hold') {
    stdin.readLineSync();
  }
  if (!store.close()) exit(3);
}
