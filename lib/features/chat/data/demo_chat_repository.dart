import '../domain/chat_repository.dart';
import '../domain/chat_client_id.dart';
import '../domain/outgoing_receipt.dart';

/// Synthetic transport only. No server, personal data or action execution.
class DemoChatRepository implements ChatRepository {
  final _proposals = <String, ChatProposal>{};
  final _receipts = <String, ProposalReceipt>{};
  final _outgoingVerifier = _DemoOutgoingReceiptVerifier();
  OutgoingReceiptVerifier get outgoingReceiptVerifier => _outgoingVerifier;

  String _key(String chatId, String turnId, String proposalId) =>
      '$chatId/$turnId/$proposalId';

  @override
  Stream<TurnSnapshot> send({
    required String chatId,
    required String text,
    required String turnId,
    required ChatTurnMode mode,
  }) async* {
    final user = ChatMessage(
      id: '$turnId:user',
      role: MessageRole.user,
      text: text,
    );
    // Separate explicit synthetic recipient receipts, not derived from the
    // generation phase or the fact that a snapshot was rendered.
    final acceptedAt = DateTime.utc(2026, 1, 1).millisecondsSinceEpoch ~/ 1000;
    final delivered = _outgoingVerifier.issue(
      chatId: chatId,
      turnId: turnId,
      messageId: user.id,
      text: text,
      acceptedAt: acceptedAt,
      deliveredAt: acceptedAt + 1,
    );
    yield TurnSnapshot(
      chatId: chatId,
      turnId: turnId,
      messages: [user],
      acceptedUserMessageId: user.id,
      outgoingReceipts: [delivered],
      isFinal: false,
    );
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final assistant = ChatMessage(
      id: '$turnId:assistant',
      role: MessageRole.assistant,
      text: mode == ChatTurnMode.demoProposal
          ? 'Demo proposal / Демонстрационное предложение'
          : 'Демонстрационный ответ / Demo response',
    );
    final proposals = <ChatProposal>[];
    if (mode == ChatTurnMode.demoProposal) {
      final proposal = ChatProposal(
        id: '$turnId:proposal',
        chatId: chatId,
        turnId: turnId,
        messageId: assistant.id,
        title: 'Sample note / Пример заметки',
        details: 'Preview only / Ничего не сохраняется',
        isDemo: true,
      );
      _proposals[_key(chatId, turnId, proposal.id)] = proposal;
      proposals.add(proposal);
    }
    yield TurnSnapshot(
      chatId: chatId,
      turnId: turnId,
      messages: [user, assistant],
      acceptedUserMessageId: user.id,
      outgoingReceipts: [
        _outgoingVerifier.issue(
          chatId: chatId,
          turnId: turnId,
          messageId: user.id,
          text: text,
          acceptedAt: acceptedAt,
          deliveredAt: acceptedAt + 1,
          readAt: acceptedAt + 2,
        ),
      ],
      isFinal: true,
      proposals: proposals,
    );
  }

  @override
  Future<ProposalReceipt> decide({
    required ChatProposal proposal,
    required ProposalDecision decision,
  }) async {
    final key = _key(proposal.chatId, proposal.turnId, proposal.id);
    // Never accept a made-up or modified proposal object in this fixture.
    if (!identical(_proposals[key], proposal)) {
      throw StateError('Unknown demo proposal');
    }
    final existing = _receipts[key];
    if (existing != null) {
      if (existing.decision != decision) {
        throw StateError('Proposal already decided');
      }
      return existing;
    }
    final receipt = ProposalReceipt(
      id: '${proposal.id}:receipt',
      chatId: proposal.chatId,
      turnId: proposal.turnId,
      proposalId: proposal.id,
      decision: decision,
      isDemo: true,
    );
    // Record before yielding so duplicate calls cannot issue another receipt.
    _receipts[key] = receipt;
    await Future<void>.delayed(const Duration(milliseconds: 120));
    return receipt;
  }
}

/// This verifier can attest only the exact objects emitted by this disposable
/// demo repository. It is not owner/device authentication and cannot yield an
/// authenticated/real status. A new demo session receives a fresh instance.
class _DemoOutgoingReceiptVerifier implements OutgoingReceiptVerifier {
  @override
  final scope = OutgoingReceiptScope(
    actorId: 'demo-owner',
    deviceId: 'demo-device',
    sessionId: newChatClientId(),
    generation: 1,
    grantEpoch: 1,
    recipientId: 'demo-assistant',
  );
  @override
  OutgoingReceiptOrigin get origin => OutgoingReceiptOrigin.synthetic;
  final _issued = <OutgoingReceiptEvidence>{};
  OutgoingReceiptEvidence issue({
    required String chatId,
    required String turnId,
    required String messageId,
    required String text,
    required int acceptedAt,
    int? deliveredAt,
    int? readAt,
  }) {
    final evidence = OutgoingReceiptEvidence(
      scope: scope,
      chatId: chatId,
      turnId: turnId,
      messageId: messageId,
      inputDigest: outgoingInputDigest(text),
      acceptedAt: acceptedAt,
      deliveredAt: deliveredAt,
      readAt: readAt,
      recipientAckSupported: true,
    );
    if (_issued.length >= 256) _issued.remove(_issued.first);
    _issued.add(evidence);
    return evidence;
  }

  @override
  bool verify(OutgoingReceiptEvidence evidence) => _issued.contains(evidence);
}
