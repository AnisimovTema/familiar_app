import 'package:flutter/material.dart';
import 'app/app.dart';
import 'features/chat/data/demo_chat_repository.dart';

void main() {
  runApp(AssistessaApp(repository: DemoChatRepository()));
}
