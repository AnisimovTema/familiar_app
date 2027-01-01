import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_controls.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'credits_screen.dart';
import '../../appearance/presentation/appearance_cubit.dart';
import '../../appearance/presentation/appearance_settings.dart';
import '../../diagnostics/domain/diagnostics.dart';
import '../../diagnostics/presentation/diagnostic_screen.dart';
import '../../organizer/presentation/organizer_read_bloc.dart';
import '../../schedule/presentation/schedule_read_bloc.dart';
import '../../runtime_settings/presentation/runtime_settings_bloc.dart';
import '../../runtime_settings/presentation/runtime_settings_screen.dart';
import '../../auth/presentation/auth_security_panel.dart';
import '../../files/presentation/files_screen.dart';
import '../../organizer/presentation/organizer_labels.dart';
import '../../organizer/presentation/organizer_screen.dart';
import '../../schedule/presentation/schedule_labels.dart';
import '../../schedule/presentation/schedule_screen.dart';
import '../../memory/presentation/memory_labels.dart';
import '../../memory/presentation/memory_screen.dart';
import '../../plugins/presentation/plugin_catalog_screen.dart';
import '../../mobile_pairing/presentation/paired_chat_lab_bloc.dart';
import '../../mobile_pairing/presentation/paired_chat_lab_screen.dart';
import '../../mobile_pairing/presentation/delegated_read_lab_bloc.dart';
import '../../mobile_pairing/presentation/delegated_read_lab_screen.dart';
import '../../../shared/presentation/familiar_editorial.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final organizerRead = context.read<OrganizerReadBloc?>() != null;
    final scheduleRead = context.read<ScheduleReadBloc?>() != null;
    final pairedLab = context.read<PairedChatLabAccess?>();
    final delegatedLab = context.watch<DelegatedReadLabAccess?>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    orgText(context, 'Profile', 'Профиль'),
                    style: FamiliarEditorialType.page(context),
                  ),
                ),
                const SizedBox(height: 12),
                FamiliarEditorialSurface(
                  radius: 24,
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
                                  style: FamiliarEditorialType.detail(context),
                                ),
                                Text(
                                  orgText(
                                    context,
                                    'Demo · offline',
                                    'Демо · не подключена',
                                  ),
                                  style: FamiliarEditorialType.secondary(
                                    context,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  orgText(
                                    context,
                                    'Real connection, including iPhone, is not configured. Device pairing is still in development.',
                                    'Реальное подключение, в том числе с iPhone, не настроено. Привязка устройства ещё в разработке.',
                                  ),
                                  key: const Key('profileRealConnectionStatus'),
                                  style: FamiliarEditorialType.secondary(
                                    context,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        orgText(context, 'What she is doing', 'Чем занята'),
                        style: FamiliarEditorialType.section(context),
                      ),
                      Text(
                        orgText(
                          context,
                          'No real activity, mood or load data available.',
                          'Нет реальных данных об активности, настроении или нагрузке.',
                        ),
                        style: FamiliarEditorialType.secondary(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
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
                              style: FamiliarEditorialType.item(context),
                            ),
                            Text(
                              orgText(
                                context,
                                'No personal account connected',
                                'Личный аккаунт не подключён',
                              ),
                              style: FamiliarEditorialType.secondary(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (context.read<AppearanceCubit?>() != null) ...[
                  const AppearanceSettings(),
                  const SizedBox(height: 16),
                ],
                if (context.read<RuntimeSettingsBloc?>() != null) ...[
                  FamiliarTile(
                    contentPadding: EdgeInsets.zero,
                    key: const Key('profileRuntimeSettings'),
                    leading: const FamiliarIcon(FamiliarGlyph.tune),
                    title: Text(runtimeHeading(context)),
                    subtitle: Text(
                      runtimeText(context, 'Local demo', 'Локальное демо'),
                    ),
                    trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                    onTap: () => openRuntimeSettings(context),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 12),
                FamiliarSectionHeading(
                  orgText(context, 'Tools', 'Инструменты'),
                ),
                const SizedBox(height: 4),
                Text(
                  orgText(
                    context,
                    organizerRead || scheduleRead
                        ? 'Demo and isolated read-only tools'
                        : 'Local demo tools',
                    organizerRead || scheduleRead
                        ? 'Демо и изолированное чтение'
                        : 'Локальные демо-инструменты',
                  ),
                  style: FamiliarEditorialType.meta(context),
                ),
                const SizedBox(height: 6),
                Column(
                  children: [
                    FamiliarTile(
                      key: const Key('profileFiles'),
                      leading: const FamiliarIcon(FamiliarGlyph.folderOutlined),
                      title: Text(fileText(context, 'Files', 'Файлы')),
                      trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                      onTap: () => openFiles(context),
                    ),
                    const FamiliarEditorialDivider(),
                    FamiliarTile(
                      key: const Key('profileOrganizer'),
                      leading: const FamiliarIcon(FamiliarGlyph.checklistRtl),
                      title: Text(orgHeading(context)),
                      subtitle: organizerRead
                          ? Text(
                              orgText(
                                context,
                                'Read-only fixture',
                                'Только чтение · изолированный контур',
                              ),
                            )
                          : null,
                      trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                      onTap: () => openOrganizer(context),
                    ),
                    const FamiliarEditorialDivider(),
                    FamiliarTile(
                      key: const Key('profileSchedule'),
                      leading: const FamiliarIcon(
                        FamiliarGlyph.eventNoteOutlined,
                      ),
                      title: Text(scheduleHeading(context)),
                      subtitle: scheduleRead
                          ? Text(
                              scheduleText(
                                context,
                                'Read-only fixture',
                                'Только чтение · изолированный контур',
                              ),
                            )
                          : null,
                      trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                      onTap: () => openSchedule(context),
                    ),
                    const FamiliarEditorialDivider(),
                    FamiliarTile(
                      key: const Key('profileMemory'),
                      leading: const FamiliarIcon(
                        FamiliarGlyph.psychologyOutlined,
                      ),
                      title: Text(memoryHeading(context)),
                      trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                      onTap: () => openMemoryDevelopment(context),
                    ),
                    const FamiliarEditorialDivider(),
                    FamiliarTile(
                      key: const Key('profilePlugins'),
                      leading: const FamiliarIcon(FamiliarGlyph.hubOutlined),
                      title: Text(pluginHeading(context)),
                      trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                      onTap: () => openPluginCatalog(context),
                    ),
                  ],
                ),
                const FamiliarEditorialDivider(),
                if (Diagnostics.active case final log?)
                  FamiliarTile(
                    key: const Key('profileDiagnostics'),
                    title: Text(orgText(context, 'Diagnostics', 'Диагностика')),
                    subtitle: Text(
                      orgText(
                        context,
                        'Review and share local log',
                        'Просмотр и отправка локального журнала',
                      ),
                    ),
                    trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                    onTap: () {
                      if (!context.mounted ||
                          !identical(Diagnostics.active, log) ||
                          !log.available) {
                        return;
                      }
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DiagnosticScreen(log: log),
                        ),
                      );
                    },
                  )
                else
                  FamiliarTile(
                    title: Text(
                      orgText(context, 'Activity log', 'Журнал действий'),
                    ),
                    subtitle: Text(
                      orgText(context, 'In development', 'В разработке'),
                    ),
                  ),
                const FamiliarEditorialDivider(),
                FamiliarTile(
                  key: const Key('profileCredits'),
                  title: Text(
                    orgText(
                      context,
                      'Credits and licenses',
                      'Авторы и лицензии',
                    ),
                  ),
                  trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CreditsScreen(),
                    ),
                  ),
                ),
                if (pairedLab != null) ...[
                  const FamiliarEditorialDivider(),
                  FamiliarTile(
                    key: const Key('profilePairedChatLab'),
                    title: Text(
                      orgText(
                        context,
                        'Paired chat fixture',
                        'Связанный чат · контур',
                      ),
                    ),
                    subtitle: Text(
                      orgText(
                        context,
                        'Isolated synthetic lab only',
                        'Только изолированный тестовый контур',
                      ),
                    ),
                    trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                    onTap: () => openPairedChatLab(context, pairedLab),
                  ),
                ],
                if (delegatedLab != null)
                  StreamBuilder<void>(
                    stream: delegatedLab.invalidations,
                    builder: (context, _) => delegatedLab.available
                        ? Column(
                            children: [
                              const FamiliarEditorialDivider(),
                              FamiliarTile(
                                key: const Key('profileDelegatedReadLab'),
                                title: Text(
                                  orgText(
                                    context,
                                    'Delegated read lab',
                                    'Сеанс чтения · лаборатория',
                                  ),
                                ),
                                subtitle: Text(
                                  orgText(
                                    context,
                                    'Private synthetic test only',
                                    'Только приватный тестовый контур',
                                  ),
                                ),
                                trailing: const FamiliarIcon(
                                  FamiliarGlyph.chevronRight,
                                ),
                                onTap: () =>
                                    openDelegatedReadLab(context, delegatedLab),
                              ),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                const SizedBox(height: 24),
                FamiliarSectionHeading(
                  orgText(context, 'Account & protection', 'Аккаунт и защита'),
                ),
                const SizedBox(height: 6),
                const AuthSecurityPanel(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
