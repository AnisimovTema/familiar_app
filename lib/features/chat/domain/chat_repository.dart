enum MessageRole { user, assistant }

class ChatMessage {
  const ChatMessage({required this.id, required this.role, required this.text});
  final String id;
  final MessageRole role;
  final String text;
}

/// Each event is a complete snapshot for one turn, not a string delta.
/// Transport implementation must preserve stable IDs and isolate chat scope.
class TurnSnapshot {
  const TurnSnapshot({
    required this.turnId,
    required this.messages,
    required this.isFinal,
  });
  final String turnId;
  final List<ChatMessage> messages;
  final bool isFinal;
}

abstract interface class ChatRepository {
  Stream<TurnSnapshot> send({required String text, required String turnId});
}
