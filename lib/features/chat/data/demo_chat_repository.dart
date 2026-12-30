import '../domain/chat_repository.dart';

/// Synthetic transport only. No server, personal data or action execution.
class DemoChatRepository implements ChatRepository {
  final _proposals = <String, ChatProposal>{};
  final _receipts = <String, ProposalReceipt>{};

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
    yield TurnSnapshot(
      chatId: chatId,
      turnId: turnId,
      messages: [user],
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
