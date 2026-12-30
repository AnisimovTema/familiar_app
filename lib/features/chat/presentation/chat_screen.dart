import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/chat_repository.dart';
import 'chat_bloc.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty || context.read<ChatBloc>().state.isSending) return;
    context.read<ChatBloc>().add(ChatSubmitted(text));
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    return BlocBuilder<ChatBloc, ChatState>(
      builder: (context, state) => Column(
        children: [
          ListTile(
            title: Text(ru ? 'Личный чат' : 'Personal chat'),
            subtitle: Text(
              ru
                  ? 'Демо · без подключения к ядру'
                  : 'Demo · not connected to Core',
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: state.messages.length,
              itemBuilder: (_, index) {
                final message = state.messages[index];
                final isUser = message.role == MessageRole.user;
                return Align(
                  alignment: isUser
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Card(
                    color: isUser
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(message.text),
                    ),
                  ),
                );
              },
            ),
          ),
          if (state.isSending) const LinearProgressIndicator(),
          if (state.error)
            Text(
              ru
                  ? 'Не удалось получить ответ.'
                  : 'Could not receive a response.',
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('chatInput'),
                    controller: _controller,
                    decoration: InputDecoration(
                      hintText: ru ? 'Сообщение' : 'Message',
                    ),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                  ),
                ),
                IconButton(
                  key: const Key('chatSend'),
                  tooltip: ru ? 'Отправить' : 'Send',
                  onPressed: state.isSending ? null : _send,
                  icon: const Icon(Icons.arrow_upward),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
