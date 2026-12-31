import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_controls.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'credits_screen.dart';
import '../../runtime_settings/presentation/runtime_settings_bloc.dart';
import '../../runtime_settings/presentation/runtime_settings_screen.dart';
import '../../auth/presentation/auth_security_panel.dart';
import '../../files/presentation/files_screen.dart';
import '../../organizer/presentation/organizer_labels.dart';
import '../../organizer/presentation/organizer_screen.dart';
import '../../organizer/presentation/organizer_read_bloc.dart';
import '../../schedule/presentation/schedule_labels.dart';
import '../../schedule/presentation/schedule_screen.dart';
import '../../memory/presentation/memory_labels.dart';
import '../../memory/presentation/memory_screen.dart';
import '../../../shared/presentation/glass_panel.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    orgText(context, 'Profile', 'Профиль'),
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: 8),
                GlassPanel(
                  radius: 24,
                  shadow: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 30,
                            backgroundColor:
                                theme.colorScheme.secondaryContainer,
                            child: FamiliarIcon(
                              FamiliarGlyph.autoAwesome,
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Assistessa',
                                  style: theme.textTheme.titleLarge,
                                ),
                                Text(
                                  orgText(context, 'Demo mode', 'Демо-режим'),
                                ),
                                Text(
                                  orgText(context, 'Offline', 'Не подключена'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        orgText(context, 'What she is doing', 'Чем занята'),
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        orgText(
                          context,
                          'No real activity, mood or load data available.',
                          'Нет реальных данных об активности, настроении или нагрузке.',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                GlassPanel(
                  child: Row(
                    children: [
                      const CircleAvatar(
                        child: FamiliarIcon(FamiliarGlyph.personOutline),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              orgText(
                                context,
                                'Demo user',
                                'Демо-пользователь',
                              ),
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              orgText(
                                context,
                                'No personal account connected',
                                'Личный аккаунт не подключён',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const AuthSecurityPanel(),
                const SizedBox(height: 8),
                if (context.read<RuntimeSettingsBloc?>() != null) ...[
                  GlassPanel(
                    padding: EdgeInsets.zero,
                    child: FamiliarTile(
                      key: const Key('profileRuntimeSettings'),
                      leading: const FamiliarIcon(FamiliarGlyph.tune),
                      title: Text(runtimeHeading(context)),
                      subtitle: Text(
                        runtimeText(context, 'Local demo', 'Локальное демо'),
                      ),
                      trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                      onTap: () => openRuntimeSettings(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  child: Text(
                    orgText(context, 'Tools', 'Инструменты'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 6),
                GlassPanel(
                  radius: 16,
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      FamiliarTile(
                        key: const Key('profileFiles'),
                        leading: const FamiliarIcon(
                          FamiliarGlyph.folderOutlined,
                        ),
                        title: Text(fileText(context, 'Files', 'Файлы')),
                        subtitle: Text(
                          fileText(context, 'Local demo', 'Локальное демо'),
                        ),
                        trailing: const FamiliarIcon(
                          FamiliarGlyph.chevronRight,
                        ),
                        onTap: () => openFiles(context),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      FamiliarTile(
                        key: const Key('profileOrganizer'),
                        leading: const FamiliarIcon(FamiliarGlyph.checklistRtl),
                        title: Text(orgHeading(context)),
                        subtitle: Text(
                          context.read<OrganizerReadBloc?>() == null
                              ? orgText(context, 'Local demo', 'Локальное демо')
                              : orgText(
                                  context,
                                  'Read-only fixture',
                                  'Только чтение · изолированный контур',
                                ),
                        ),
                        trailing: const FamiliarIcon(
                          FamiliarGlyph.chevronRight,
                        ),
                        onTap: () => openOrganizer(context),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      FamiliarTile(
                        key: const Key('profileSchedule'),
                        leading: const FamiliarIcon(
                          FamiliarGlyph.eventNoteOutlined,
                        ),
                        title: Text(scheduleHeading(context)),
                        subtitle: Text(
                          scheduleText(context, 'Local demo', 'Локальное демо'),
                        ),
                        trailing: const FamiliarIcon(
                          FamiliarGlyph.chevronRight,
                        ),
                        onTap: () => openSchedule(context),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      FamiliarTile(
                        key: const Key('profileMemory'),
                        leading: const FamiliarIcon(
                          FamiliarGlyph.psychologyOutlined,
                        ),
                        title: Text(memoryHeading(context)),
                        subtitle: Text(
                          memoryText(context, 'Local demo', 'Локальное демо'),
                        ),
                        trailing: const FamiliarIcon(
                          FamiliarGlyph.chevronRight,
                        ),
                        onTap: () => openMemoryDevelopment(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                GlassPanel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (final title in [
                        orgText(context, 'Activity log', 'Журнал действий'),
                      ])
                        FamiliarTile(
                          title: Text(title),
                          subtitle: Text(
                            orgText(context, 'In development', 'В разработке'),
                          ),
                        ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      FamiliarTile(
                        key: const Key('profileCredits'),
                        title: Text(
                          orgText(
                            context,
                            'Credits and licenses',
                            'Авторы и лицензии',
                          ),
                        ),
                        trailing: const FamiliarIcon(
                          FamiliarGlyph.chevronRight,
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const CreditsScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
