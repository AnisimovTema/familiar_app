import 'outgoing_receipt.dart';

enum MessageRole { user, assistant }

enum ChatTurnMode { message, demoProposal }

enum ChatDeliveryState {
  queued,
  running,
  complete,
  partial,
  failed,
  interrupted,
}

enum ProposalDecision { approve, reject }

enum ChatFailureKind {
  invalidRequest,
  unauthorized,
  forbidden,
  notFound,
  conflict,
  rateLimited,
  unavailable,
  network,
  timeout,
  protocol,
  unsupported,
  generation,
}

/// Safe, typed failure without raw request/response data or credentials.
/// Retryability refers to the same immutable client_id and request, not
/// generating a new turn or repeating a decision with new identifiers.
class ChatFailure implements Exception {
  const ChatFailure(
    this.kind, {
    this.statusCode,
    this.retryAfter,
    this.canRetrySameRequest = false,
  });

  final ChatFailureKind kind;
  final int? statusCode;
  final Duration? retryAfter;
  final bool canRetrySameRequest;

  @override
  String toString() => 'ChatFailure(${kind.name}, status: $statusCode)';
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    this.state = ChatDeliveryState.complete,
  });
  final String id;
  final MessageRole role;
  final String text;
  final ChatDeliveryState state;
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
/// turnId is the originating client_id; serverTurnId is Core's numeric id.
/// acceptedUserMessageId replaces, rather than duplicates, the optimistic row.
class TurnSnapshot {
  const TurnSnapshot({
    required this.chatId,
    required this.turnId,
    required this.messages,
    required this.isFinal,
    this.serverTurnId,
    this.acceptedUserMessageId,
    this.state,
    this.proposals = const [],
    this.outgoingReceipts = const [],
  });
  final String chatId;
  final String turnId;
  final List<ChatMessage> messages;
  final bool isFinal;
  final int? serverTurnId;
  final String? acceptedUserMessageId;
  final ChatDeliveryState? state;
  final List<ChatProposal> proposals;

  /// Explicit typed evidence only; never inferred from the snapshot itself.
  /// No current production transport emits it.
  final List<OutgoingReceiptEvidence> outgoingReceipts;
}

class ChatHistoryPage {
  ChatHistoryPage({
    required this.chatId,
    required List<ChatMessage> messages,
    required this.nextBefore,
  }) : messages = List.unmodifiable(messages);

  final String chatId;
  final List<ChatMessage> messages;

  /// Oldest numeric ID in a full page; null means that page was not full.
  /// A full page can still be the last one, so readers must allow empty pages.
  final int? nextBefore;
}

abstract interface class ChatHistoryRepository {
  Future<ChatHistoryPage> loadMessages({
    required String chatId,
    int? before,
    int limit = 60,
  });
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
