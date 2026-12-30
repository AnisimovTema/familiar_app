import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/chat_repository.dart';

sealed class ChatEvent {
  const ChatEvent();
}

class ChatSubmitted extends ChatEvent {
  const ChatSubmitted(this.text);
  final String text;
}

class ChatState {
  ChatState({
    List<ChatMessage> messages = const [],
    this.isSending = false,
    this.error = false,
  }) : messages = List.unmodifiable(messages);
  final List<ChatMessage> messages;
  final bool isSending;
  final bool error;
}

class ChatBloc extends Bloc<ChatEvent, ChatState> {
  ChatBloc(this._repository) : super(ChatState()) {
    on<ChatSubmitted>(_submit);
  }

  final ChatRepository _repository;
  int _sequence = 0;

  Future<void> _submit(ChatSubmitted event, Emitter<ChatState> emit) async {
    final text = event.text.trim();
    if (text.isEmpty || state.isSending) return;
    final id = 'demo-${++_sequence}';
    final prior = [...state.messages];
    final user = ChatMessage(
      id: '$id:user',
      role: MessageRole.user,
      text: text,
    );
    final byId = <String, ChatMessage>{
      for (final message in prior) message.id: message,
      user.id: user,
    };
    emit(ChatState(messages: byId.values.toList(), isSending: true));
    var completed = false;
    try {
      await for (final snapshot in _repository.send(text: text, turnId: id)) {
        if (snapshot.turnId != id) continue;
        final next = <String, ChatMessage>{
          for (final message in prior) message.id: message,
          user.id: user,
          for (final message in snapshot.messages) message.id: message,
        };
        emit(
          ChatState(
            messages: next.values.toList(),
            isSending: !snapshot.isFinal,
          ),
        );
        if (snapshot.isFinal) {
          completed = true;
          break;
        }
      }
      if (!completed) emit(ChatState(messages: state.messages, error: true));
    } catch (_) {
      emit(ChatState(messages: state.messages, error: true));
    }
  }
}
