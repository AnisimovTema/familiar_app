import 'package:flutter_test/flutter_test.dart';
import 'package:assistessa_app/features/chat/domain/chat_repository.dart';
import 'package:assistessa_app/features/chat/presentation/chat_bloc.dart';

class _Repository implements ChatRepository {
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
    const wrong = ChatMessage(
      id: 'foreign',
      role: MessageRole.assistant,
      text: 'wrong',
    );
    yield const TurnSnapshot(turnId: 'other', messages: [wrong], isFinal: true);
    yield TurnSnapshot(
      turnId: turnId,
      messages: [
        user,
        ChatMessage(
          id: '$turnId:assistant',
          role: MessageRole.assistant,
          text: 'partial',
        ),
      ],
      isFinal: false,
    );
    yield TurnSnapshot(
      turnId: turnId,
      messages: [
        user,
        ChatMessage(
          id: '$turnId:assistant',
          role: MessageRole.assistant,
          text: 'complete',
        ),
      ],
      isFinal: true,
    );
  }
}

void main() {
  test(
    'merges snapshots by stable ID, ignores different turn and preserves prior turns',
    () async {
      final bloc = ChatBloc(_Repository());
      final first = bloc.stream.firstWhere(
        (s) => !s.isSending && s.messages.isNotEmpty,
      );
      bloc.add(const ChatSubmitted('first'));
      final a = await first;
      expect(a.messages.map((e) => e.text), ['first', 'complete']);
      final second = bloc.stream.firstWhere(
        (s) => !s.isSending && s.messages.length == 4,
      );
      bloc.add(const ChatSubmitted('second'));
      final b = await second;
      expect(b.messages.map((e) => e.text), [
        'first',
        'complete',
        'second',
        'complete',
      ]);
      await bloc.close();
    },
  );
}
