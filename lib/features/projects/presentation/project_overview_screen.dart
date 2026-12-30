import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../domain/workspace.dart';

class ProjectOverviewScreen extends StatelessWidget {
  const ProjectOverviewScreen({
    required this.project,
    required this.chats,
    required this.onOpenChat,
    this.onOpenFiles,
    super.key,
  });
  final WorkspaceProject project;
  final List<WorkspaceChat> chats;
  final ValueChanged<String> onOpenChat;
  final VoidCallback? onOpenFiles;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final theme = Theme.of(context);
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
        _Section(
          title: ru ? 'Описание' : 'Description',
          children: [Text(project.description)],
        ),
        _Section(
          title: ru ? 'Сводка и прогресс' : 'Summary and progress',
          children: [
            Text(project.summary),
            const SizedBox(height: 8),
            Text(
              ru
                  ? '${project.completedSteps} из ${project.steps.length} этапов'
                  : '${project.completedSteps} of ${project.steps.length} steps',
              key: const Key('projectProgressLabel'),
            ),
            const SizedBox(height: 8),
            FamiliarLinearProgress(
              key: const Key('projectProgress'),
              value: project.progress,
              semanticsLabel: ru ? 'Прогресс по этапам' : 'Step progress',
              semanticsValue: '${(project.progress * 100).round()}%',
              borderRadius: BorderRadius.circular(8),
            ),
            for (final step in project.steps)
              Padding(
                padding: const EdgeInsets.only(top: 8),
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
        _Section(
          title: ru ? 'Общие инструкции' : 'Shared instructions',
          children: [
            for (final instruction in project.instructions)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(instruction),
              ),
          ],
        ),
        _Section(
          title: ru ? 'Контекст и память' : 'Context and memory',
          children: [
            Text(
              ru
                  ? 'Пример общей области контекста. Обучение и извлечение из памяти пока не подключены.'
                  : 'Example shared context. Memory retrieval and learning are not connected.',
              style: theme.textTheme.labelMedium,
            ),
            for (final fact in project.context)
              FamiliarTile(
                key: Key('projectFact:${fact.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(fact.text),
                subtitle: Text(fact.source),
                leading: const FamiliarIcon(FamiliarGlyph.psychologyOutlined),
              ),
          ],
        ),
        _Section(
          title: ru ? 'Файлы' : 'Files',
          children: [
            Text(
              ru
                  ? 'Демонстрационные названия, файлы не загружены.'
                  : 'Sample names only, no files uploaded.',
              style: theme.textTheme.labelMedium,
            ),
            if (onOpenFiles != null)
              FamiliarTile(
                key: const Key('projectOpenFiles'),
                leading: const FamiliarIcon(FamiliarGlyph.folderOutlined),
                title: Text(ru ? 'Открыть демо-файлы' : 'Open demo files'),
                trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                contentPadding: EdgeInsets.zero,
                onTap: onOpenFiles,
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
        _Section(
          title: ru ? 'Чаты проекта' : 'Project chats',
          children: [
            for (final chat in chats)
              FamiliarTile(
                key: Key('projectChat:${chat.id}'),
                contentPadding: EdgeInsets.zero,
                leading: const FamiliarIcon(FamiliarGlyph.chatBubbleOutline),
                title: Text(chat.title),
                trailing: const FamiliarIcon(FamiliarGlyph.chevronRight),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onOpenChat(chat.id);
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );
}
