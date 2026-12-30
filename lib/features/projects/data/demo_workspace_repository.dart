import '../domain/workspace.dart';

/// Bounded, deterministic examples; no user or assistant data, no actual file
/// paths, no retrieval or synchronization. Shared project notes are illustrative.
class DemoWorkspaceRepository implements WorkspaceRepository {
  const DemoWorkspaceRepository({required this.russian});
  final bool russian;

  String _t(String ru, String en) => russian ? ru : en;

  @override
  WorkspaceCatalog load() => WorkspaceCatalog(
    personalChatId: 'demo-personal',
    projects: [
      WorkspaceProject(
        id: 'demo-project-library',
        title: _t('Демо: библиотека', 'Demo: Library'),
        description: _t(
          'Пример проекта домашнего чтения.',
          'Example home-reading project.',
        ),
        summary: _t(
          'Список книг подготовлен. Следующий шаг — сверить порядок чтения.',
          'The book list is drafted. Next: review the reading order.',
        ),
        steps: [
          ProjectStep(
            _t('Составить перечень', 'Draft the list'),
            completed: true,
          ),
          ProjectStep(
            _t('Сгруппировать темы', 'Group topics'),
            completed: true,
          ),
          ProjectStep(
            _t('Сверить порядок', 'Review the order'),
            completed: false,
          ),
        ],
        instructions: [
          _t(
            'Учитывать только материалы этого проекта.',
            'Use only materials from this project.',
          ),
          _t(
            'Сначала показывать короткую сводку.',
            'Start with a short summary.',
          ),
        ],
        context: [
          ProjectContextFact(
            id: 'demo-library-fact-1',
            text: _t(
              'В учебном примере три темы для чтения.',
              'The sample has three reading topics.',
            ),
            source: _t('Демонстрационная сводка', 'Sample summary'),
          ),
        ],
        files: [
          ProjectFile(
            id: 'demo-library-file-1',
            name: 'reading-list.md',
            kind: _t('Пример Markdown', 'Markdown sample'),
          ),
        ],
      ),
      WorkspaceProject(
        id: 'demo-project-studio',
        title: _t('Демо: студия', 'Demo: Studio'),
        description: _t(
          'Пример проекта для творческих эскизов.',
          'Example creative-sketch project.',
        ),
        summary: _t(
          'Согласован один из четырёх примерных этапов.',
          'One of four sample stages is completed.',
        ),
        steps: [
          ProjectStep(_t('Определить тему', 'Choose a theme'), completed: true),
          ProjectStep(
            _t('Подготовить эскиз', 'Draft a sketch'),
            completed: false,
          ),
          ProjectStep(_t('Обсудить форму', 'Discuss layout'), completed: false),
          ProjectStep(
            _t('Завершить макет', 'Finish the mockup'),
            completed: false,
          ),
        ],
        instructions: [
          _t(
            'Не смешивать эскизы с другими проектами.',
            'Keep sketches separate from other projects.',
          ),
        ],
        context: [
          ProjectContextFact(
            id: 'demo-studio-fact-1',
            text: _t(
              'Условная палитра: тёплые оттенки.',
              'Sample palette: warm colors.',
            ),
            source: _t('Демонстрационный эскиз', 'Sample sketch'),
          ),
        ],
        files: [
          ProjectFile(
            id: 'demo-studio-file-1',
            name: 'sketch-notes.txt',
            kind: _t('Пример текста', 'Text sample'),
          ),
        ],
      ),
    ],
    chats: [
      WorkspaceChat(
        id: 'demo-personal',
        title: _t('Личный чат', 'Personal chat'),
      ),
      WorkspaceChat(
        id: 'demo-library-reading',
        projectId: 'demo-project-library',
        title: _t('План чтения', 'Reading plan'),
      ),
      WorkspaceChat(
        id: 'demo-library-review',
        projectId: 'demo-project-library',
        title: _t('Обсуждение книг', 'Book discussion'),
      ),
      WorkspaceChat(
        id: 'demo-studio-sketch',
        projectId: 'demo-project-studio',
        title: _t('Эскизы', 'Sketches'),
      ),
      WorkspaceChat(
        id: 'demo-studio-layout',
        projectId: 'demo-project-studio',
        title: _t('Композиция', 'Layout'),
      ),
    ],
  );
}
