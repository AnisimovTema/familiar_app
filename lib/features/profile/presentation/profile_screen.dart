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
    final palette = FamiliarEditorialTheme.of(context);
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
                    style: FamiliarEditorialType.page(context)
                        .copyWith(fontSize: 32, fontWeight: FontWeight.w700),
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
                            radius: 24,
                            backgroundColor: palette.selection,
                            child: FamiliarIcon(
                              FamiliarGlyph.autoAwesome,
                              color: palette.accent,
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
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        orgText(
                          context,
                          'Device pairing is not configured (including iPhone). Still in development.',
                          'Привязка устройств, включая iPhone, ещё не настроена. В разработке.',
                        ),
                        key: const Key('profileRealConnectionStatus'),
                        style: FamiliarEditorialType.secondary(context),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        orgText(context, 'What she is doing', 'Чем занята'),
                        style: FamiliarEditorialType.section(context),
                      ),
                      Text(
                        orgText(
                          context,
                          'No actual activity, mood or load data yet.',
                          'Нет данных об активности, настроении и нагрузке.',
                        ),
                        style: FamiliarEditorialType.secondary(context),
                      ),
                      const SizedBox(height: 8),
                      const FamiliarInsetSeparator(leadingInset: 0),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: palette.selection,
                            child: FamiliarIcon(
                              FamiliarGlyph.personOutline,
                              color: palette.accent,
                            ),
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
                                  style: FamiliarEditorialType.secondary(
                                    context,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (context.read<AppearanceCubit?>() != null ||
                    context.read<RuntimeSettingsBloc?>() != null) ...[
                  FamiliarSectionHeading(
                    orgText(context, 'Settings', 'Настройки'),
                  ),
                  const SizedBox(height: 8),
                  FamiliarInsetGroup(
                    children: [
                      if (context.read<AppearanceCubit?>() != null)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(12, 12, 12, 10),
                          child: AppearanceSettings(),
                        ),
                      if (context.read<RuntimeSettingsBloc?>() != null) ...[
                        if (context.read<AppearanceCubit?>() != null)
                          const FamiliarInsetSeparator(),
                        FamiliarTile(
                          key: const Key('profileRuntimeSettings'),
                          leading: const FamiliarSettingsGlyph(
                            FamiliarGlyph.tune,
                          ),
                          title: Text(runtimeHeading(context)),
                          subtitle: Text(
                            runtimeText(
                              context,
                              'Local demo',
                              'Локальное демо',
                            ),
                          ),
                          trailing: FamiliarIcon(
                            FamiliarGlyph.chevronRight,
                            size: 16,
                            color: palette.meta,
                          ),
                          onTap: () => openRuntimeSettings(context),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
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
                const SizedBox(height: 8),
                FamiliarInsetGroup(
                  children: [
                    FamiliarTile(
                      key: const Key('profileFiles'),
                      leading: const FamiliarIcon(
                        FamiliarGlyph.folderOutlined,
                        size: 22,
                      ),
                      title: Text(fileText(context, 'Files', 'Файлы')),
                      trailing: FamiliarIcon(
                        FamiliarGlyph.chevronRight,
                        size: 16,
                        color: palette.meta,
                      ),
                      onTap: () => openFiles(context),
                    ),
                    FamiliarTile(
                      key: const Key('profileOrganizer'),
                      leading: const FamiliarIcon(
                        FamiliarGlyph.checklistRtl,
                        size: 22,
                      ),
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
                      trailing: FamiliarIcon(
                        FamiliarGlyph.chevronRight,
                        size: 16,
                        color: palette.meta,
                      ),
                      onTap: () => openOrganizer(context),
                    ),
                    FamiliarTile(
                      key: const Key('profileSchedule'),
                      leading: const FamiliarIcon(
                        FamiliarGlyph.eventNoteOutlined,
                        size: 22,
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
                      trailing: FamiliarIcon(
                        FamiliarGlyph.chevronRight,
                        size: 16,
                        color: palette.meta,
                      ),
                      onTap: () => openSchedule(context),
                    ),
                    const FamiliarInsetSeparator(),
                    FamiliarTile(
                      key: const Key('profileMemory'),
                      leading: const FamiliarIcon(
                        FamiliarGlyph.psychologyOutlined,
                        size: 22,
                      ),
                      title: Text(memoryHeading(context)),
                      trailing: FamiliarIcon(
                        FamiliarGlyph.chevronRight,
                        size: 16,
                        color: palette.meta,
                      ),
                      onTap: () => openMemoryDevelopment(context),
                    ),
                    FamiliarTile(
                      key: const Key('profilePlugins'),
                      leading: const FamiliarIcon(
                        FamiliarGlyph.hubOutlined,
                        size: 22,
                      ),
                      title: Text(pluginHeading(context)),
                      trailing: FamiliarIcon(
                        FamiliarGlyph.chevronRight,
                        size: 16,
                        color: palette.meta,
                      ),
                      onTap: () => openPluginCatalog(context),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                FamiliarSectionHeading(
                  orgText(context, 'About & logs', 'О приложении и журнале'),
                ),
                const SizedBox(height: 8),
                FamiliarInsetGroup(
                  children: [
                    if (Diagnostics.active case final log?)
                      FamiliarTile(
                        key: const Key('profileDiagnostics'),
                        title: Text(
                          orgText(context, 'Diagnostics', 'Диагностика'),
                        ),
                        subtitle: Text(
                          orgText(
                            context,
                            'Review and share local log',
                            'Просмотр и отправка локального журнала',
                          ),
                        ),
                        trailing: FamiliarIcon(
                          FamiliarGlyph.chevronRight,
                          size: 16,
                          color: palette.meta,
                        ),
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
                    FamiliarTile(
                      key: const Key('profileCredits'),
                      title: Text(
                        orgText(
                          context,
                          'Credits and licenses',
                          'Авторы и лицензии',
                        ),
                      ),
                      trailing: FamiliarIcon(
                        FamiliarGlyph.chevronRight,
                        size: 16,
                        color: palette.meta,
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CreditsScreen(),
                        ),
                      ),
                    ),
                    if (pairedLab != null) ...[
                      const FamiliarInsetSeparator(),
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
                        trailing: FamiliarIcon(
                          FamiliarGlyph.chevronRight,
                          size: 16,
                          color: palette.meta,
                        ),
                        onTap: () => openPairedChatLab(context, pairedLab),
                      ),
                    ],
                    if (delegatedLab != null)
                      StreamBuilder<void>(
                        stream: delegatedLab.invalidations,
                        builder: (context, _) => delegatedLab.available
                            ? Column(
                                children: [
                                  const FamiliarInsetSeparator(),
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
                                    onTap: () => openDelegatedReadLab(
                                      context,
                                      delegatedLab,
                                    ),
                                  ),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                  ],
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
