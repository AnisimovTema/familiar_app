import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_controls.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/glass_panel.dart';
import '../../../shared/presentation/familiar_editorial.dart';
import '../../quick_notes/domain/quick_notes.dart';
import '../domain/workspace.dart';
import 'workspace_bloc.dart';

class WorkspaceDrawer extends StatelessWidget {
  const WorkspaceDrawer({
    required this.onOpenChat,
    required this.onOpenProject,
    required this.onOpenNotes,
    super.key,
  });
  final ValueChanged<String> onOpenChat;
  final ValueChanged<String> onOpenProject;
  final ValueChanged<QuickNoteScope> onOpenNotes;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';

    return Drawer(
      key: const Key('workspaceDrawer'),
      width: (MediaQuery.sizeOf(context).width - 20).clamp(0, 340).toDouble(),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: GlassPanel(
            blur: true,
            radius: 24,
            padding: const EdgeInsets.all(8),
            child: BlocBuilder<WorkspaceBloc, WorkspaceState>(
              builder: (context, state) => Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(
                            ru ? 'Чаты' : 'Conversations',
                            style: FamiliarEditorialType.detail(context),
                          ),
                        ),
                      ),
                      FamiliarIconButton(
                        key: const Key('workspaceClose'),
                        tooltip: ru ? 'Закрыть меню' : 'Close menu',
                        icon: const FamiliarIcon(FamiliarGlyph.close),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        ru
                            ? 'Демо · локальные примеры'
                            : 'Demo · local examples',
                        style: FamiliarEditorialType.meta(context),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ChatRow(
                            chat: state.catalog.chat(
                              state.catalog.personalChatId,
                            )!,
                            selected:
                                state.activeChatId ==
                                state.catalog.personalChatId,
                            onTap: () =>
                                onOpenChat(state.catalog.personalChatId),
                          ),
                          _NotesRow(
                            scope: const QuickNoteScope.personal(),
                            title: ru ? 'Личные заметки' : 'Personal notes',
                            onTap: () =>
                                onOpenNotes(const QuickNoteScope.personal()),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 20, 8, 6),
                            child: Text(
                              ru ? 'Проекты' : 'Projects',
                              style: FamiliarEditorialType.section(context),
                            ),
                          ),
                          for (final project in state.catalog.projects)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FamiliarTile(
                                          key: Key(
                                            'workspaceProject:${project.id}',
                                          ),
                                          contentPadding: const EdgeInsets.only(
                                            left: 8,
                                          ),
                                          leading: const FamiliarIcon(
                                            FamiliarGlyph.folderOutlined,
                                          ),
                                          title: Text(
                                            project.title,
                                            style: FamiliarEditorialType.item(
                                              context,
                                            ),
                                          ),
                                          trailing: const FamiliarIcon(
                                            FamiliarGlyph.chevronRight,
                                            size: 16,
                                          ),
                                          onTap: () =>
                                              onOpenProject(project.id),
                                        ),
                                      ),
                                      FamiliarIconButton(
                                        key: Key(
                                          'workspaceToggle:${project.id}',
                                        ),
                                        tooltip:
                                            state.expandedProjectIds.contains(
                                              project.id,
                                            )
                                            ? (ru
                                                  ? 'Свернуть чаты'
                                                  : 'Collapse chats')
                                            : (ru
                                                  ? 'Развернуть чаты'
                                                  : 'Expand chats'),
                                        icon: FamiliarIcon(
                                          state.expandedProjectIds.contains(
                                                project.id,
                                              )
                                              ? FamiliarGlyph.expandLess
                                              : FamiliarGlyph.expandMore,
                                        ),
                                        onPressed: () {
                                          HapticFeedback.selectionClick();
                                          context.read<WorkspaceBloc>().add(
                                            WorkspaceProjectToggled(project.id),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                  if (state.expandedProjectIds.contains(
                                    project.id,
                                  ))
                                    _NotesRow(
                                      scope: QuickNoteScope.project(project.id),
                                      title: ru
                                          ? 'Заметки проекта'
                                          : 'Project notes',
                                      onTap: () => onOpenNotes(
                                        QuickNoteScope.project(project.id),
                                      ),
                                      inset: true,
                                    ),
                                  if (state.expandedProjectIds.contains(
                                    project.id,
                                  ))
                                    for (final chat
                                        in state.catalog.chatsForProject(
                                          project.id,
                                        ))
                                      _ChatRow(
                                        chat: chat,
                                        selected: state.activeChatId == chat.id,
                                        onTap: () => onOpenChat(chat.id),
                                        inset: true,
                                      ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({
    required this.chat,
    required this.selected,
    required this.onTap,
    this.inset = false,
  });
  final WorkspaceChat chat;
  final bool selected, inset;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => FamiliarTile(
    key: Key('workspaceChat:${chat.id}'),
    contentPadding: EdgeInsets.only(left: inset ? 32 : 8, right: 8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    selected: selected,
    selectedTileColor: FamiliarEditorialTheme.of(context).selection,
    leading: FamiliarIcon(
      chat.isPersonal
          ? FamiliarGlyph.personOutline
          : FamiliarGlyph.chatBubbleOutline,
    ),
    title: Text(
      chat.title,
      style: (selected
          ? FamiliarEditorialType.item(context)
          : FamiliarEditorialType.body(context)),
    ),
    trailing: selected
        ? const FamiliarIcon(FamiliarGlyph.check, size: 18)
        : null,
    onTap: onTap,
  );
}

class _NotesRow extends StatelessWidget {
  const _NotesRow({
    required this.scope,
    required this.title,
    required this.onTap,
    this.inset = false,
  });
  final QuickNoteScope scope;
  final String title;
  final VoidCallback onTap;
  final bool inset;
  @override
  Widget build(BuildContext context) => FamiliarTile(
    key: Key('workspaceNotes:${scope.key}'),
    contentPadding: EdgeInsets.only(left: inset ? 32 : 8, right: 8),
    leading: const FamiliarIcon(FamiliarGlyph.stickyNote2Outlined),
    title: Text(title, style: FamiliarEditorialType.body(context)),
    trailing: const FamiliarIcon(FamiliarGlyph.chevronRight, size: 18),
    onTap: onTap,
  );
}
