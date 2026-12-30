import 'dart:async';

import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/chat/domain/chat_repository.dart';
import 'package:familiar/features/chat/domain/outgoing_receipt.dart';
import 'package:familiar/features/chat/presentation/chat_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

const scope = OutgoingReceiptScope(
  actorId: 'fixture-owner',
  deviceId: 'fixture-device',
  sessionId: 'fixture-session',
  generation: 3,
  grantEpoch: 4,
  recipientId: 'fixture-recipient',
);
OutgoingReceiptScope otherScope({
  String? actor,
  String? device,
  String? session,
  int? generation,
  int? epoch,
  String? recipient,
}) => OutgoingReceiptScope(
  actorId: actor ?? scope.actorId,
  deviceId: device ?? scope.deviceId,
  sessionId: session ?? scope.sessionId,
  generation: generation ?? scope.generation,
  grantEpoch: epoch ?? scope.grantEpoch,
  recipientId: recipient ?? scope.recipientId,
);

/// Test-only trusted seam: requires object emitted by this exact fixture.
/// No production authentication or transport is implemented by this test.
class _VerifiedFixture implements OutgoingReceiptVerifier {
  @override
  OutgoingReceiptScope scope;
  @override
  final OutgoingReceiptOrigin origin;
  _VerifiedFixture({
    this.scope = const OutgoingReceiptScope(
      actorId: 'fixture-owner',
      deviceId: 'fixture-device',
      sessionId: 'fixture-session',
      generation: 3,
      grantEpoch: 4,
      recipientId: 'fixture-recipient',
    ),
    this.origin = OutgoingReceiptOrigin.authenticated,
  });
  bool active = true;
  final issued = <OutgoingReceiptEvidence>{};
  @override
  bool verify(OutgoingReceiptEvidence evidence) =>
      active && issued.contains(evidence);
  OutgoingReceiptEvidence issue({
    OutgoingReceiptScope? receiptScope,
    String chat = 'chat',
    String turn = 'turn',
    String message = 'server:42',
    String text = 'hello',
    int? accepted = 100,
    int? delivered,
    int? read,
    bool supported = true,
  }) {
    final e = OutgoingReceiptEvidence(
      scope: receiptScope ?? scope,
      chatId: chat,
      turnId: turn,
      messageId: message,
      inputDigest: outgoingInputDigest(text),
      acceptedAt: accepted,
      deliveredAt: delivered,
      readAt: read,
      recipientAckSupported: supported,
    );
    issued.add(e);
    return e;
  }
}

OutgoingReceiptLedger start([OutgoingReceiptVerifier? verifier]) =>
    OutgoingReceiptLedger.start(
      chatId: 'chat',
      turnId: 'turn',
      optimisticId: 'turn:user',
      text: 'hello',
      verifier: verifier,
    );

class NoAckRepository implements ChatRepository {
  NoAckRepository({
    this.accepted = false,
    this.failure,
    this.generationFailure = false,
    this.gate,
  });
  final bool accepted, generationFailure;
  final ChatFailure? failure;
  final Completer<void>? gate;
  late String turn, usedChat, text;
  @override
  Stream<TurnSnapshot> send({
    required String chatId,
    required String text,
    required String turnId,
    required ChatTurnMode mode,
  }) async* {
    turn = turnId;
    usedChat = chatId;
    this.text = text;
    await gate?.future;
    if (failure != null) throw failure!;
    final user = ChatMessage(
      id: accepted ? 'server:42' : '$turnId:user',
      role: MessageRole.user,
      text: text,
    );
    yield TurnSnapshot(
      chatId: chatId,
      turnId: turnId,
      messages: [
        user,
        ChatMessage(
          id: '$turnId:assistant',
          role: MessageRole.assistant,
          text: 'Demo fixture answer',
          state: generationFailure
              ? ChatDeliveryState.failed
              : ChatDeliveryState.complete,
        ),
      ],
      acceptedUserMessageId: accepted ? user.id : null,
      isFinal: true,
      state: generationFailure
          ? ChatDeliveryState.failed
          : ChatDeliveryState.complete,
    );
  }

  @override
  Future<ProposalReceipt> decide({
    required ChatProposal proposal,
    required ProposalDecision decision,
  }) async => throw const ChatFailure(ChatFailureKind.unsupported);
}

Future<ChatState> submit(ChatBloc bloc) async {
  final result = bloc.stream.firstWhere(
    (s) => !s.isSending && s.messages.isNotEmpty,
  );
  bloc.add(const ChatSubmitted('hello'));
  return result;
}

void main() {
  test(
    'no authority: queued/accepted/final/failed are distinct and never a check',
    () {
      final fixture = _VerifiedFixture();
      final pending = start();
      expect(pending.status.kind, OutgoingStatusKind.sending);
      expect(pending.finish().status.kind, OutgoingStatusKind.unknown);
      expect(
        pending.finish(explicitSendFailure: true).status.kind,
        OutgoingStatusKind.sendFailed,
      );
      final accepted = pending.bindPersistedRow('server:42');
      expect(accepted.status.kind, OutgoingStatusKind.accepted);
      expect(accepted.status.checkCount, 0);
      expect(accepted.finish().status.kind, OutgoingStatusKind.accepted);
      expect(
        accepted.observe(fixture.issue(delivered: 101, read: 102), fixture),
        same(accepted),
      );
      expect(
        pending.bindPersistedRow('turn:user').finish().status.kind,
        OutgoingStatusKind.unknown,
      );
    },
  );
  test('verified exact nullable timestamps: accepted no check, delivered one, read two; no regress or conflicting time', () {
    final fixture = _VerifiedFixture();
    var ledger = start(fixture).bindPersistedRow('server:42');
    final accepted = fixture.issue();
    ledger = ledger.observe(accepted, fixture);
    expect(ledger.status.checkCount, 0);
    final delivered = fixture.issue(delivered: 101);
    ledger = ledger.observe(delivered, fixture);
    expect(ledger.status.kind, OutgoingStatusKind.delivered);
    expect(ledger.status.checkCount, 1);
    expect(ledger.observe(accepted, fixture), same(ledger));
    expect(ledger.observe(delivered, fixture), same(ledger));
    expect(
      ledger.observe(fixture.issue(delivered: 103), fixture),
      same(ledger),
    );
    expect(ledger.observe(fixture.issue(read: 102), fixture), same(ledger));
    final read = fixture.issue(delivered: 101, read: 102);
    ledger = ledger.observe(read, fixture);
    expect(ledger.status.kind, OutgoingStatusKind.read);
    expect(ledger.status.checkCount, 2);
    expect(ledger.observe(delivered, fixture), same(ledger));
    expect(ledger.observe(read, fixture), same(ledger));
    expect(ledger.finish(explicitSendFailure: true), same(ledger));
    // Out-of-order read is safe only when the explicit snapshot includes the
    // delivered prerequisite, not inferred from text generation.
    expect(
      start(fixture)
          .bindPersistedRow('server:42')
          .observe(read, fixture)
          .status
          .checkCount,
      2,
    );
  });
  test('foreign scope, row, digest, invalid prerequisite, unissued and revoked proof fail closed', () {
    final fixture = _VerifiedFixture();
    final ledger = start(fixture).bindPersistedRow('server:42');
    for (final foreign in [
      fixture.issue(chat: 'other', delivered: 101),
      fixture.issue(turn: 'other', delivered: 101),
      fixture.issue(message: 'server:43', delivered: 101),
      fixture.issue(text: 'changed', delivered: 101),
      for (final s in [
        otherScope(actor: 'other'),
        otherScope(device: 'other'),
        otherScope(session: 'other'),
        otherScope(generation: 4),
        otherScope(epoch: 5),
        otherScope(recipient: 'other'),
      ])
        fixture.issue(receiptScope: s, delivered: 101),
      fixture.issue(accepted: null, delivered: 101),
      fixture.issue(delivered: 99),
      fixture.issue(read: 102),
      fixture.issue(delivered: 101, supported: false),
      fixture.issue(delivered: 101, read: 100),
      OutgoingReceiptEvidence(
        scope: scope,
        chatId: 'chat',
        turnId: 'turn',
        messageId: 'server:42',
        inputDigest: outgoingInputDigest('hello'),
        acceptedAt: 100,
        deliveredAt: 101,
        recipientAckSupported: true,
      ),
    ]) {
      expect(ledger.observe(foreign, fixture), same(ledger));
    }
    final wrongOrigin = _VerifiedFixture(
      origin: OutgoingReceiptOrigin.synthetic,
    );
    expect(
      ledger.observe(wrongOrigin.issue(delivered: 101), wrongOrigin),
      same(ledger),
    );
    final valid = fixture.issue(delivered: 101);
    expect(start(fixture).observe(valid, fixture).status.checkCount, 0);
    fixture.active = false;
    expect(ledger.observe(valid, fixture), same(ledger));
    fixture.active = true;
    fixture.scope = otherScope(generation: 4);
    expect(ledger.observe(valid, fixture), same(ledger));
  });
  test('BLoC reconciles accepted ID but waits for exact late verified receipts after answer', () async {
    final gate = Completer<void>(),
        repo = NoAckRepository(accepted: true, gate: gate);
    final verifier = _VerifiedFixture();
    final bloc = ChatBloc(repo, chatId: 'chat', receiptVerifier: verifier);
    addTearDown(bloc.close);
    final sending = bloc.stream.firstWhere((s) => s.isSending);
    final done = bloc.stream.firstWhere(
      (s) => !s.isSending && s.messages.isNotEmpty,
    );
    bloc.add(const ChatSubmitted('hello'));
    final queued = await sending;
    expect(queued.outgoing.values.single.kind, OutgoingStatusKind.sending);
    gate.complete();
    final accepted = await done;
    expect(accepted.outgoing.keys, ['server:42']);
    expect(accepted.outgoing['server:42']!.kind, OutgoingStatusKind.accepted);
    expect(accepted.outgoing['server:42']!.checkCount, 0);
    final foreign = verifier.issue(
      turn: repo.turn,
      chat: 'other',
      delivered: 101,
    );
    bloc.add(ChatReceiptObserved(foreign));
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.outgoing['server:42']!.checkCount, 0);
    final delivered = bloc.stream.firstWhere(
      (s) => s.outgoing['server:42']?.checkCount == 1,
    );
    bloc.add(
      ChatReceiptObserved(verifier.issue(turn: repo.turn, delivered: 101)),
    );
    await delivered;
    final read = bloc.stream.firstWhere(
      (s) => s.outgoing['server:42']?.checkCount == 2,
    );
    final proof = verifier.issue(turn: repo.turn, delivered: 101, read: 102);
    bloc.add(ChatReceiptObserved(proof));
    await read;
    bloc.add(ChatReceiptObserved(proof));
    bloc.add(
      ChatReceiptObserved(verifier.issue(turn: repo.turn, delivered: 101)),
    );
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.outgoing['server:42']!.checkCount, 2);
    final other = ChatBloc(
      NoAckRepository(accepted: true),
      chatId: 'chat',
      receiptVerifier: _VerifiedFixture(
        scope: otherScope(session: 'new-session'),
      ),
    );
    addTearDown(other.close);
    await submit(other);
    other.add(ChatReceiptObserved(proof));
    await Future<void>.delayed(Duration.zero);
    expect(other.state.outgoing.values.single.checkCount, 0);
  });
  test('generation complete/failed is not receipt; explicit send failure differs from timeout', () async {
    final complete = ChatBloc(NoAckRepository());
    addTearDown(complete.close);
    expect(
      (await submit(complete)).outgoing.values.single.kind,
      OutgoingStatusKind.unknown,
    );
    final failedGeneration = ChatBloc(
      NoAckRepository(accepted: true, generationFailure: true),
    );
    addTearDown(failedGeneration.close);
    final stored = await submit(failedGeneration);
    expect(stored.error, isTrue);
    expect(stored.outgoing.values.single.kind, OutgoingStatusKind.accepted);
    expect(stored.outgoing.values.single.checkCount, 0);
    for (final pair in [
      (ChatFailureKind.invalidRequest, OutgoingStatusKind.sendFailed),
      (ChatFailureKind.timeout, OutgoingStatusKind.unknown),
      (ChatFailureKind.network, OutgoingStatusKind.unknown),
    ]) {
      final bloc = ChatBloc(NoAckRepository(failure: ChatFailure(pair.$1)));
      addTearDown(bloc.close);
      final result = await submit(bloc);
      expect(result.error, isTrue);
      expect(result.outgoing.values.single.kind, pair.$2);
      expect(result.outgoing.values.single.checkCount, 0);
    }
  });
  test('demo fixture only verifies its own explicit synthetic objects, fresh session cannot authenticate them', () async {
    final repo = DemoChatRepository();
    final snapshots = await repo
        .send(
          chatId: 'chat',
          text: 'hello',
          turnId: 'turn',
          mode: ChatTurnMode.message,
        )
        .toList();
    final first = snapshots.first.outgoingReceipts.single,
        last = snapshots.last.outgoingReceipts.single;
    expect(first.deliveredAt, isNotNull);
    expect(first.readAt, isNull);
    expect(last.readAt, isNotNull);
    var ledger = start(repo.outgoingReceiptVerifier)
        .bindPersistedRow('turn:user');
    ledger = ledger.observe(first, repo.outgoingReceiptVerifier);
    expect(ledger.status.synthetic, isTrue);
    expect(ledger.status.checkCount, 1);
    ledger = ledger.observe(last, repo.outgoingReceiptVerifier);
    expect(ledger.status.checkCount, 2);
    expect(ledger.status.origin, OutgoingReceiptOrigin.synthetic);
    final different = DemoChatRepository();
    expect(different.outgoingReceiptVerifier.verify(last), isFalse);
    expect(
      start(different.outgoingReceiptVerifier)
          .bindPersistedRow('turn:user')
          .observe(last, different.outgoingReceiptVerifier)
          .status
          .checkCount,
      0,
    );
    final noGate = ChatBloc(repo, chatId: 'chat');
    addTearDown(noGate.close);
    expect((await submit(noGate)).outgoing.values.single.checkCount, 0);
  });
}
