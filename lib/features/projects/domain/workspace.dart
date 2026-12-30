/// Synthetic project catalogue. Project membership is explicit and immutable;
/// this is local navigation metadata, not a Core ACL or memory import.
class WorkspaceChat {
  const WorkspaceChat({required this.id, required this.title, this.projectId});
  final String id, title;
  final String? projectId;
  bool get isPersonal => projectId == null;
}

class ProjectStep {
  const ProjectStep(this.title, {required this.completed});
  final String title;
  final bool completed;
}

class ProjectContextFact {
  const ProjectContextFact({
    required this.id,
    required this.text,
    required this.source,
  });
  final String id, text, source;
}

class ProjectFile {
  const ProjectFile({required this.id, required this.name, required this.kind});
  final String id, name, kind;
}

class WorkspaceProject {
  WorkspaceProject({
    required this.id,
    required this.title,
    required this.description,
    required this.summary,
    required List<ProjectStep> steps,
    required List<String> instructions,
    required List<ProjectContextFact> context,
    required List<ProjectFile> files,
  }) : steps = List.unmodifiable(steps),
       instructions = List.unmodifiable(instructions),
       context = List.unmodifiable(context),
       files = List.unmodifiable(files);
  final String id, title, description, summary;
  final List<ProjectStep> steps;
  final List<String> instructions;
  final List<ProjectContextFact> context;
  final List<ProjectFile> files;
  int get completedSteps => steps.where((step) => step.completed).length;
  double get progress => steps.isEmpty ? 0 : completedSteps / steps.length;
}

class WorkspaceCatalog {
  WorkspaceCatalog({
    required List<WorkspaceProject> projects,
    required List<WorkspaceChat> chats,
    required this.personalChatId,
  }) : projects = List.unmodifiable(projects),
       chats = List.unmodifiable(chats) {
    final projectIds = projects.map((project) => project.id).toSet();
    final chatIds = chats.map((chat) => chat.id).toSet();
    if (projects.any((project) => project.id.isEmpty) ||
        chats.any((chat) => chat.id.isEmpty) ||
        projectIds.length != projects.length ||
        chatIds.length != chats.length ||
        chats.where((chat) => chat.isPersonal).length != 1 ||
        chats.any(
          (chat) =>
              chat.projectId != null && !projectIds.contains(chat.projectId),
        ) ||
        !chats.any((chat) => chat.id == personalChatId && chat.isPersonal)) {
      throw ArgumentError('Invalid synthetic workspace membership');
    }
  }

  final List<WorkspaceProject> projects;
  final List<WorkspaceChat> chats;
  final String personalChatId;

  WorkspaceChat? chat(String id) {
    for (final chat in chats) {
      if (chat.id == id) return chat;
    }
    return null;
  }

  WorkspaceProject? project(String id) {
    for (final project in projects) {
      if (project.id == id) return project;
    }
    return null;
  }

  List<WorkspaceChat> chatsForProject(String id) => project(id) == null
      ? const []
      : List.unmodifiable(chats.where((chat) => chat.projectId == id));
}

abstract interface class WorkspaceRepository {
  WorkspaceCatalog load();
}
