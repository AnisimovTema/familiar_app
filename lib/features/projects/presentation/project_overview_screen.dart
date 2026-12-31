import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/workspace.dart';

enum _ProjectSection { steps, instructions, memory, files }

/// The overview is a compact, read-only view over the existing demo catalogue.
/// Expansion is route-local presentation state, not project context or memory.
class ProjectOverviewScreen extends StatefulWidget {
  const ProjectOverviewScreen({
    required this.project,
    required this.chats,
    required this.onOpenChat,
    this.onOpenFiles,
    this.onOpenOrganizer,
    super.key,
  });
  final WorkspaceProject project;
  final List<WorkspaceChat> chats;
  final ValueChanged<String> onOpenChat;
  final VoidCallback? onOpenFiles, onOpenOrganizer;

  @override
  State<ProjectOverviewScreen> createState() => _ProjectOverviewScreenState();
}

class _ProjectOverviewScreenState extends State<ProjectOverviewScreen> {
  final _expanded = <_ProjectSection>{};

  @override
  void didUpdateWidget(covariant ProjectOverviewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project.id != widget.project.id) _expanded.clear();
  }

  void _toggle(_ProjectSection section) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!_expanded.remove(section)) _expanded.add(section);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final theme = Theme.of(context);
    final project = widget.project;
    // The existing WorkspaceCatalog already scopes membership. Do not render a
    // foreign chat even if a future fixture caller supplies a wider list.
    final chats = widget.chats
        .where((chat) => chat.projectId == project.id)
        .toList(growable: false);
    return GlassFeaturePage(
      title: project.title,
      children: [
        Text(
          ru
              ? 'Демо-проект · данные и файлы условные'
              : 'Demo project · sample data and files only',
          key: const Key('projectDemoLabel'),
          style: theme.textTheme.labelMedium,
        ),
        const SizedBox(height: 8),
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                ru ? 'Описание' : 'Description',
                style: theme.textTheme.labelMedium,
              ),
              Text(project.description),
              const SizedBox(height: 8),
              Text(
                ru ? 'Сводка и прогресс' : 'Summary and progress',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(project.summary),
              const SizedBox(height: 8),
              Text(
                ru
                    ? '${project.completedSteps} из ${project.steps.length} этапов'
                    : '${project.completedSteps} of ${project.steps.length} steps',
                key: const Key('projectProgressLabel'),
              ),
              const SizedBox(height: 6),
              FamiliarLinearProgress(
                key: const Key('projectProgress'),
                value: project.progress,
                semanticsLabel: ru ? 'Прогресс по этапам' : 'Step progress',
                semanticsValue: '${(project.progress * 100).round()}%',
                borderRadius: BorderRadius.circular(8),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Chats are the primary destination and remain directly actionable.
        GlassPanel(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _HeadingWithCount(
                title: ru ? 'Чаты проекта' : 'Project chats',
                count: chats.length,
              ),
              if (chats.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(ru ? 'Чатов пока нет.' : 'No project chats yet.'),
                ),
              for (final chat in chats)
                FamiliarTile(
                  key: Key('projectChat:${chat.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: const FamiliarIcon(FamiliarGlyph.chatBubbleOutline),
                  title: Text(chat.title),
                  trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onOpenChat(chat.id);
                    Navigator.of(context).pop();
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _tile(
          section: _ProjectSection.files,
          icon: const FamiliarIcon(FamiliarGlyph.folderOutlined),
          title: ru ? 'Файлы' : 'Files',
          count: project.files.length,
          action: widget.onOpenFiles == null
              ? null
              : FamiliarIconButton(
                  key: const Key('projectOpenFiles'),
                  tooltip: ru ? 'Открыть демо-файлы' : 'Open demo files',
                  icon: const FamiliarIcon(
                    FamiliarGlyph.chevronRight,
                    size: 18,
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    widget.onOpenFiles?.call();
                  },
                ),
          children: [
            Text(
              ru
                  ? 'Демонстрационные названия, файлы не загружены.'
                  : 'Sample names only, no files uploaded.',
              style: theme.textTheme.labelMedium,
            ),
            if (project.files.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(ru ? 'Файлов пока нет.' : 'No project files yet.'),
              ),
            for (final file in project.files)
              FamiliarTile(
                key: Key('projectFile:${file.id}'),
                contentPadding: EdgeInsets.zero,
                leading: const FamiliarIcon(FamiliarGlyph.descriptionOutlined),
                title: Text(file.name),
                subtitle: Text(file.kind),
              ),
          ],
        ),
        if (widget.onOpenOrganizer != null) ...[
          GlassPanel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: FamiliarTile(
              key: const Key('projectOpenOrganizer'),
              contentPadding: EdgeInsets.zero,
              leading: const FamiliarIcon(FamiliarGlyph.checklistRtl),
              title: Text(ru ? 'Органайзер проекта' : 'Project organizer'),
              subtitle: Text(
                ru
                    ? 'Изолированный контур · только чтение'
                    : 'Isolated fixture · read only',
              ),
              trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
              onTap: widget.onOpenOrganizer,
            ),
          ),
          const SizedBox(height: 8),
        ],
        _tile(
          section: _ProjectSection.steps,
          icon: const FamiliarIcon(FamiliarGlyph.checklistRtl),
          title: ru ? 'Этапы' : 'Steps',
          count: project.steps.length,
          children: [
            if (project.steps.isEmpty)
              Text(ru ? 'Этапов пока нет.' : 'No steps yet.'),
            for (final step in project.steps)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    FamiliarIcon(
                      step.completed
                          ? FamiliarGlyph.checkCircleOutline
                          : FamiliarGlyph.radioButtonUnchecked,
                      size: 20,
                      semanticLabel: step.completed
                          ? (ru ? 'Готово' : 'Completed')
                          : (ru ? 'Ожидает' : 'Pending'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(step.title)),
                  ],
                ),
              ),
          ],
        ),
        _tile(
          section: _ProjectSection.instructions,
          icon: const Icon(Icons.subject_outlined),
          title: ru ? 'Общие инструкции' : 'Shared instructions',
          count: project.instructions.length,
          children: [
            if (project.instructions.isEmpty)
              Text(ru ? 'Инструкций пока нет.' : 'No shared instructions yet.'),
            for (final instruction in project.instructions)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 3),
                      child: Icon(Icons.circle, size: 6),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(instruction)),
                  ],
                ),
              ),
          ],
        ),
        _tile(
          section: _ProjectSection.memory,
          icon: const FamiliarIcon(FamiliarGlyph.psychologyOutlined),
          title: ru ? 'Контекст и память' : 'Context and memory',
          count: project.context.length,
          children: [
            Text(
              ru
                  ? 'Пример общей области контекста. Обучение и извлечение из памяти пока не подключены.'
                  : 'Example shared context. Memory retrieval and learning are not connected.',
              style: theme.textTheme.labelMedium,
            ),
            if (project.context.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(ru ? 'Фактов пока нет.' : 'No context facts yet.'),
              ),
            for (final fact in project.context)
              FamiliarTile(
                key: Key('projectFact:${fact.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(fact.text),
                subtitle: Text(fact.source),
              ),
          ],
        ),
      ],
    );
  }

  Widget _tile({
    required _ProjectSection section,
    required Widget icon,
    required String title,
    required int count,
    required List<Widget> children,
    Widget? action,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: _OverviewTile(
      id: section.name,
      icon: icon,
      title: title,
      count: count,
      expanded: _expanded.contains(section),
      onToggle: () => _toggle(section),
      action: action,
      children: children,
    ),
  );
}

class _HeadingWithCount extends StatelessWidget {
  const _HeadingWithCount({required this.title, required this.count});
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      const SizedBox(width: 8),
      Text('$count', style: Theme.of(context).textTheme.labelMedium),
    ],
  );
}

/// Compact horizontal tile; expanded content remains inline and accessible.
/// The file shortcut is an independent button, not an ambiguous second tap.
class _OverviewTile extends StatelessWidget {
  const _OverviewTile({
    required this.id,
    required this.icon,
    required this.title,
    required this.count,
    required this.expanded,
    required this.onToggle,
    required this.children,
    this.action,
  });
  final String id, title;
  final Widget icon;
  final int count;
  final bool expanded;
  final VoidCallback onToggle;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) => GlassPanel(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                expanded: expanded,
                child: FamiliarTile(
                  key: Key('projectSection:$id'),
                  onTap: onToggle,
                  contentPadding: EdgeInsets.zero,
                  leading: icon,
                  title: Text(title),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$count',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      const SizedBox(width: 8),
                      FamiliarIcon(
                        expanded
                            ? FamiliarGlyph.expandLess
                            : FamiliarGlyph.expandMore,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (action != null) ...[const SizedBox(width: 4), action!],
          ],
        ),
        if (expanded) ...[
          const Divider(height: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ],
      ],
    ),
  );
}
