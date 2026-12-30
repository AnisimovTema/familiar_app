import 'package:flutter/material.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final headings = ru
        ? ['Требует внимания', 'Сегодня', 'Вчера', 'Недавние']
        : ['Needs attention', 'Today', 'Yesterday', 'Recent'];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          ru ? 'Всё актуальное' : 'Overview',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        for (final heading in headings)
          Card(
            child: ListTile(
              title: Text(heading),
              subtitle: Text(ru ? 'Нет записей в демо' : 'No demo entries'),
            ),
          ),
      ],
    );
  }
}
