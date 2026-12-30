enum MessageRole { user, assistant }

enum ChatTurnMode { message, demoProposal }

enum ProposalDecision { approve, reject }

class ChatMessage {
  const ChatMessage({required this.id, required this.role, required this.text});
  final String id;
  final MessageRole role;
  final String text;
}

/// Immutable proposal identity and material. A later receipt must reference the
/// exact chat, turn and proposal; it never creates another proposal.
class ChatProposal {
  const ChatProposal({
    required this.id,
    required this.chatId,
    required this.turnId,
    required this.messageId,
    required this.title,
    required this.details,
    required this.isDemo,
  });

  final String id;
  final String chatId;
  final String turnId;
  final String messageId;
  final String title;
  final String details;
  final bool isDemo;
}

class ProposalReceipt {
  const ProposalReceipt({
    required this.id,
    required this.chatId,
    required this.turnId,
    required this.proposalId,
    required this.decision,
    required this.isDemo,
  });

  final String id;
  final String chatId;
  final String turnId;
  final String proposalId;
  final ProposalDecision decision;
  final bool isDemo;

  bool matches(ChatProposal proposal, ProposalDecision expected) =>
      chatId == proposal.chatId &&
      turnId == proposal.turnId &&
      proposalId == proposal.id &&
      decision == expected &&
      isDemo == proposal.isDemo &&
      id.isNotEmpty;
}

/// Each event is a complete snapshot for one turn, not a string delta.
/// Transport implementation must preserve stable IDs and isolate chat scope.
class TurnSnapshot {
  const TurnSnapshot({
    required this.chatId,
    required this.turnId,
    required this.messages,
    required this.isFinal,
    this.proposals = const [],
  });
  final String chatId;
  final String turnId;
  final List<ChatMessage> messages;
  final bool isFinal;
  final List<ChatProposal> proposals;
}

abstract interface class ChatRepository {
  Stream<TurnSnapshot> send({
    required String chatId,
    required String text,
    required String turnId,
    required ChatTurnMode mode,
  });

  /// A receipt confirms the chosen decision, not completion of the underlying
  /// action. Production transport must validate authority and idempotency
  /// server-side. UI controls are never an authorization boundary.
  Future<ProposalReceipt> decide({
    required ChatProposal proposal,
    required ProposalDecision decision,
  });
}
