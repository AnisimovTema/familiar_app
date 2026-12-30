import '../domain/chat_repository.dart';

/// Synthetic transport only. No server, personal data or action execution.
class DemoChatRepository implements ChatRepository {
  @override
  Stream<TurnSnapshot> send({
    required String text,
    required String turnId,
  }) async* {
    final user = ChatMessage(
      id: '$turnId:user',
      role: MessageRole.user,
      text: text,
    );
    yield TurnSnapshot(turnId: turnId, messages: [user], isFinal: false);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    yield TurnSnapshot(
      turnId: turnId,
      messages: [
        user,
        ChatMessage(
          id: '$turnId:assistant',
          role: MessageRole.assistant,
          text: 'Демонстрационный ответ / Demo response',
        ),
      ],
      isFinal: true,
    );
  }
}
