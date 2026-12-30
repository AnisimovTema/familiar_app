import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:assistessa_app/app/app.dart';
import 'package:assistessa_app/features/chat/data/demo_chat_repository.dart';

void main() {
  testWidgets('send and receive demo text, retain conversation across tabs', (
    tester,
  ) async {
    await tester.pumpWidget(AssistessaApp(repository: DemoChatRepository()));
    await tester.enterText(find.byKey(const Key('chatInput')), 'Hello');
    await tester.tap(find.byKey(const Key('chatSend')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Демонстрационный ответ / Demo response'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chat_bubble_outline));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
  });
}
