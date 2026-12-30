import 'package:flutter/material.dart';
import '../../auth/presentation/auth_security_panel.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final sections = ru
        ? [
            'Цели, задачи и поручения',
            'Напоминания и события',
            'Память и развитие',
            'Журнал действий',
          ]
        : [
            'Goals, tasks and assignments',
            'Reminders and events',
            'Memory and development',
            'Activity log',
          ];
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: const Text('Familiar'),
            subtitle: Text(ru ? 'Демонстрационный режим' : 'Demo mode'),
          ),
        ),
        const SizedBox(height: 8),
        const AuthSecurityPanel(),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              for (final title in sections)
                ListTile(
                  title: Text(title),
                  subtitle: Text(ru ? 'В разработке' : 'In development'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
