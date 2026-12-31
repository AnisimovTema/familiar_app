import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:familiar/app/app.dart';
import 'package:familiar/features/auth/presentation/auth_bloc.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/chat/domain/chat_repository.dart';
import 'package:familiar/features/mobile_pairing/data/delegated_read_lab_port.dart';
import 'package:familiar/features/mobile_pairing/data/request_key_lease_codec.dart';
import 'package:familiar/features/mobile_pairing/data/request_proof_codec.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/mobile_pairing/presentation/delegated_read_lab_bloc.dart';
import 'package:familiar/features/mobile_scoped/domain/mobile_scoped_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workspace_widget_test.dart' show key, size, tap;

const _now = 1234567870;
DateTime clock() =>
    DateTime.fromMillisecondsSinceEpoch(_now * 1000, isUtc: true);
DelegatedReadReview fixtureReview() {
  final raw = jsonDecode(
    File('test/fixtures/request-key-lease-v1-public-dummy.json')
        .readAsStringSync(),
  ) as Map;
  List<int> hex(String value) => [
    for (var i = 0; i < value.length; i += 2)
      int.parse(value.substring(i, i + 2), radix: 16),
  ];
  final plan = RequestKeyLeasePlan.parse(
    hex(raw['plan_payload_hex'] as String),
    hex(raw['possession_payload_hex'] as String),
  );
  final binding = RequestProofBinding(
    deviceId: 'mdv_DDDDDDDDDDDDDDDD',
    sessionId: 'mss_SSSSSSSSSSSSSSSS',
    generation: 1,
    keyFingerprint: '3' * 64,
    coreBindingDigest: '4' * 64,
    registryBindingDigest: '5' * 64,
    tlsLeafSha256: '6' * 64,
    bearerSha256: '7' * 64,
    sessionExpiresAt: 1234567990,
    requestKeyExpiresAt: 1234567890,
    readChatIds: {1, 42},
  );
  return DelegatedReadReview(
    plan: plan,
    binding: binding,
    enrollmentFingerprint: '2' * 64,
    nowUnix: _now,
  );
}

class _Transport implements DelegatedReadTransport {
  _Transport(this.review);
  final DelegatedReadReview review;
  final stream = StreamController<void>.broadcast();
  var closed = false;
  bool wrongSession = false, failRevoke = false;
  int reads = 0, revokes = 0;
  Completer<MobileMessagePage>? pending;
  @override
  bool get isOpen => !closed;
  @override
  Stream<void> get invalidations => stream.stream;
  @override
  Future<PairedMobileSession> verifySession() async => PairedMobileSession(
    deviceId: review.deviceId,
    sessionId: wrongSession ? 'wrong' : review.sessionId,
    generation: review.generation,
    expiresAt: DateTime.fromMillisecondsSinceEpoch(
      review.expiresAt * 1000,
      isUtc: true,
    ),
  );
  @override
  Future<MobileMessagePage> loadMessages(int chatId) async {
    reads++;
    final waiting = pending;
    if (waiting != null) return waiting.future;
    return page(chatId);
  }

  MobileMessagePage page(int chatId) => MobileMessagePage(
    chatId: chatId,
    nextBefore: null,
    items: [
      MobileMessage(
        id: 1,
        chatId: chatId,
        role: MessageRole.user,
        kind: MobileMessageKind.message,
        content: 'Synthetic only',
        state: ChatDeliveryState.complete,
        createdAt: '2026-01-01 00:00:00',
      ),
    ],
  );
  @override
  Future<void> revoke() async {
    revokes++;
    close();
    if (failRevoke) throw const PairingFailure(PairingFailureKind.network);
  }

  @override
  void close() {
    if (closed) return;
    closed = true;
    stream.add(null);
    unawaited(stream.close());
  }
}

class _Port implements DelegatedReadLabPort {
  _Port() : _review = fixtureReview() {
    transport = _Transport(_review);
  }
  final DelegatedReadReview _review;
  late final _Transport transport;
  Completer<DelegatedReadTransport>? pending;
  bool closed = false;
  int opens = 0;
  @override
  DelegatedReadReview? get review => closed ? null : _review;
  @override
  Future<DelegatedReadTransport> openApproved(
    DelegatedReadReview exactReview,
  ) async {
    if (closed || !identical(exactReview, _review) || opens != 0) {
      throw const PairingFailure(PairingFailureKind.forbidden);
    }
    opens++;
    final waiting = pending;
    if (waiting != null) return waiting.future;
    return transport;
  }

  @override
  void invalidate() {
    closed = true;
  }
}

Future<void> enter(WidgetTester tester, DelegatedReadLabAccess? access) async {
  final app = FamiliarApp(repository: DemoChatRepository());
  await tester.pumpWidget(
    access == null ? app : RepositoryProvider.value(value: access, child: app),
  );
  await tester.pumpAndSettle();
  await tap(tester, 'authDemoEntry');
  await tap(tester, 'authSkipDemoPin');
  await tap(tester, 'nav:profile');
}

void main() {
  testWidgets('normal Profile has no delegated read entry', (tester) async {
    size(tester, const Size(390, 844));
    await enter(tester, null);
    expect(key('profileDelegatedReadLab'), findsNothing);
  });
  testWidgets('explicit review then cancel does not open or retain provider', (
    tester,
  ) async {
    size(tester, const Size(320, 640));
    final port = _Port();
    final access = DelegatedReadLabAccess(port: port, clock: clock);
    await enter(tester, access);
    await tap(tester, 'profileDelegatedReadLab');
    expect(port.opens, 0);
    expect(key('delegatedLabApprove'), findsOneWidget);
    await tap(tester, 'delegatedLabCancel');
    expect(port.opens, 0);
    expect(port.closed, true);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(key('profileDelegatedReadLab'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'background while in flight hides history and cancels original session',
    (tester) async {
      size(tester, const Size(390, 844));
      final port = _Port();
      final access = DelegatedReadLabAccess(port: port, clock: clock);
      await enter(tester, access);
      await tap(tester, 'profileDelegatedReadLab');
      await tap(tester, 'delegatedLabApprove');
      expect(port.opens, 1);
      await tap(tester, 'delegatedLabChat:1');
      expect(find.text('Synthetic only'), findsOneWidget);
      port.transport.pending = Completer<MobileMessagePage>();
      await tap(tester, 'delegatedLabChat:42');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      port.transport.pending!.complete(port.transport.page(42));
      await tester.pumpAndSettle();
      expect(key('delegatedLabHistory:1'), findsNothing);
      expect(port.closed, true);
      expect(port.transport.closed, true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(access.available, false);
      expect(tester.takeException(), isNull);
    },
  );
  for (final inFlight in [false, true]) {
    testWidgets('replace provider on open route (inFlight=$inFlight)', (
      tester,
    ) async {
      size(tester, const Size(390, 844));
      final old = _Port();
      final replacement = _Port();
      final originalAccess = DelegatedReadLabAccess(port: old, clock: clock);
      final replacementAccess = DelegatedReadLabAccess(
        port: replacement,
        clock: clock,
      );
      final provider = ValueNotifier<DelegatedReadLabAccess>(originalAccess);
      await tester.pumpWidget(
        ValueListenableBuilder<DelegatedReadLabAccess>(
          valueListenable: provider,
          child: FamiliarApp(repository: DemoChatRepository()),
          builder: (_, access, child) =>
              RepositoryProvider.value(value: access, child: child!),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profileDelegatedReadLab');
      await tap(tester, 'delegatedLabApprove');
      await tap(tester, 'delegatedLabChat:1');
      expect(key('delegatedLabHistory:1'), findsOneWidget);
      if (inFlight) {
        old.transport.pending = Completer<MobileMessagePage>();
        await tap(tester, 'delegatedLabChat:42');
      }
      provider.value = replacementAccess;
      await tester.pumpAndSettle();
      expect(old.closed, true);
      expect(old.transport.closed, true);
      expect(originalAccess.active, false);
      expect(key('delegatedLabClosed'), findsOneWidget);
      expect(key('delegatedLabHistory:1'), findsNothing);
      expect(old.transport.revokes, 0);
      expect(find.text('Server confirmed session revocation.'), findsNothing);
      if (inFlight) {
        old.transport.pending!.complete(old.transport.page(42));
        await tester.pumpAndSettle();
        expect(key('delegatedLabHistory:1'), findsNothing);
        expect(key('delegatedLabClosed'), findsOneWidget);
      }
      expect(replacement.opens, 0);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(key('profileDelegatedReadLab'), findsOneWidget);
      await tap(tester, 'profileDelegatedReadLab');
      expect(key('delegatedLabApprove'), findsOneWidget);
      expect(replacement.opens, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      expect(replacement.closed, true);
      expect(replacementAccess.available, false);
      expect(replacement.transport.revokes, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });
  }
  testWidgets('route pop closes connected read and ignores late history', (
    tester,
  ) async {
    size(tester, const Size(390, 844));
    final port = _Port();
    final access = DelegatedReadLabAccess(port: port, clock: clock);
    await enter(tester, access);
    await tap(tester, 'profileDelegatedReadLab');
    await tap(tester, 'delegatedLabApprove');
    await tap(tester, 'delegatedLabChat:1');
    expect(key('delegatedLabHistory:1'), findsOneWidget);
    port.transport.pending = Completer<MobileMessagePage>();
    await tap(tester, 'delegatedLabChat:42');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(port.closed, true);
    expect(port.transport.closed, true);
    expect(port.transport.revokes, 0);
    port.transport.pending!.complete(port.transport.page(42));
    await tester.pumpAndSettle();
    expect(key('profileDelegatedReadLab'), findsNothing);
    expect(key('delegatedLabHistory:1'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'unopened lease expires and removes Profile affordance without connecting',
    (tester) async {
      size(tester, const Size(390, 844));
      final port = _Port();
      final access = DelegatedReadLabAccess(port: port, clock: clock);
      await enter(tester, access);
      expect(key('profileDelegatedReadLab'), findsOneWidget);
      await tester.pump(const Duration(seconds: 21));
      await tester.pumpAndSettle();
      expect(key('profileDelegatedReadLab'), findsNothing);
      expect(port.opens, 0);
      expect(port.closed, true);
    },
  );
  testWidgets(
    'sign-out before visiting revokes injected port without connecting',
    (tester) async {
      size(tester, const Size(390, 844));
      final port = _Port();
      final access = DelegatedReadLabAccess(port: port, clock: clock);
      await enter(tester, access);
      final ctx = tester.element(key('profileDelegatedReadLab'));
      ctx.read<AuthBloc>().add(const AuthSignOutRequested());
      await tester.pumpAndSettle();
      expect(port.opens, 0);
      expect(port.closed, true);
      expect(access.available, false);
    },
  );
  test('owner identity, wrong session, expired lease or stale native completion denies', () async {
    final owner = _Port();
    final ownerAccess = DelegatedReadLabAccess(port: owner, clock: clock);
    ownerAccess.observeAppSession('owner', demo: false);
    expect(owner.closed, true);
    expect(ownerAccess.available, false);
    final changed = _Port();
    final changedAccess = DelegatedReadLabAccess(port: changed, clock: clock)
      ..observeAppSession('same', demo: true);
    changedAccess.observeAppSession('same', demo: false);
    expect(changed.closed, true);

    final port = _Port();
    final access = DelegatedReadLabAccess(port: port, clock: clock)
      ..observeAppSession('demo', demo: true);
    port.pending = Completer<DelegatedReadTransport>();
    final bloc = DelegatedReadLabBloc(access, port._review);
    final pending = bloc.approve();
    access.invalidate();
    port.pending!.complete(port.transport);
    await pending;
    expect(port.transport.closed, true);
    expect(bloc.state.stage, DelegatedLabStage.closed);
    await bloc.close();
    final wrong = _Port();
    wrong.transport.wrongSession = true;
    final other = DelegatedReadLabAccess(port: wrong, clock: clock)
      ..observeAppSession('demo', demo: true);
    final mismatch = DelegatedReadLabBloc(other, wrong._review);
    await mismatch.approve();
    expect(mismatch.state.stage, DelegatedLabStage.closed);
    await mismatch.close();
    final expired = _Port();
    final expiredAccess = DelegatedReadLabAccess(
      port: expired,
      clock: () => DateTime.fromMillisecondsSinceEpoch(1234567890 * 1000),
    )..observeAppSession('demo', demo: true);
    expect(expiredAccess.available, false);
    expect(expired.closed, true);
  });
  test(
    'foreign response denied and failed revoke never claimed confirmed',
    () async {
      final port = _Port();
      final access = DelegatedReadLabAccess(port: port, clock: clock)
        ..observeAppSession('demo', demo: true);
      final bloc = DelegatedReadLabBloc(access, port._review);
      await bloc.approve();
      await bloc.read(9);
      expect(port.transport.reads, 0);
      port.transport.pending = Completer<MobileMessagePage>();
      final read = bloc.read(1);
      port.transport.pending!.complete(port.transport.page(42));
      await read;
      expect(bloc.state.history, isEmpty);
      expect(bloc.state.stage, DelegatedLabStage.closed);
      await bloc.close();
      final failed = _Port();
      failed.transport.failRevoke = true;
      final other = DelegatedReadLabAccess(port: failed, clock: clock)
        ..observeAppSession('demo', demo: true);
      final revoke = DelegatedReadLabBloc(other, failed._review);
      await revoke.approve();
      await revoke.revoke();
      expect(revoke.state.revoked, false);
      expect(revoke.state.revokeUnconfirmed, true);
      expect(revoke.state.history, isEmpty);
      await revoke.close();
    },
  );
}
