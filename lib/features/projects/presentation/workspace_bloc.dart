import 'package:flutter_bloc/flutter_bloc.dart';

import '../../chat/domain/chat_repository.dart';
import '../../chat/data/demo_chat_repository.dart';
import '../../chat/presentation/chat_bloc.dart';
import '../domain/workspace.dart';

sealed class WorkspaceEvent {
  const WorkspaceEvent();
}

class WorkspaceChatSelected extends WorkspaceEvent {
  const WorkspaceChatSelected(this.chatId);
  final String chatId;
}

class WorkspaceProjectToggled extends WorkspaceEvent {
  const WorkspaceProjectToggled(this.projectId);
  final String projectId;
}

class WorkspaceState {
  WorkspaceState({
    required this.catalog,
    required this.activeChatId,
    Set<String> expandedProjectIds = const {},
  }) : expandedProjectIds = Set.unmodifiable(expandedProjectIds);
  final WorkspaceCatalog catalog;
  final String activeChatId;
  final Set<String> expandedProjectIds;
  WorkspaceChat get activeChat => catalog.chat(activeChatId)!;

  WorkspaceState copyWith({
    String? activeChatId,
    Set<String>? expandedProjectIds,
  }) => WorkspaceState(
    catalog: catalog,
    activeChatId: activeChatId ?? this.activeChatId,
    expandedProjectIds: expandedProjectIds ?? this.expandedProjectIds,
  );
}

/// One workspace per AuthGate session; one isolated ChatBloc per exact known
/// chat ID, lazily instantiated. Demo project chats never call the personal
/// repository (which may be an injected test/core adapter).
class WorkspaceBloc extends Bloc<WorkspaceEvent, WorkspaceState> {
  WorkspaceBloc(
    WorkspaceRepository repository,
    this._personalRepository,
    this._projectRepository, {
    this.enableDemoReceipts = false,
    this.enableDemoReactions = false,
  }) : super(_initial(repository.load())) {
    on<WorkspaceChatSelected>((event, emit) {
      final chat = state.catalog.chat(event.chatId);
      if (chat == null) return;
      final projectId = chat.projectId;
      emit(
        state.copyWith(
          activeChatId: chat.id,
          expandedProjectIds: {...state.expandedProjectIds, ?projectId},
        ),
      );
    });
    on<WorkspaceProjectToggled>((event, emit) {
      if (state.catalog.project(event.projectId) == null) return;
      final expanded = {...state.expandedProjectIds};
      if (!expanded.remove(event.projectId)) expanded.add(event.projectId);
      emit(state.copyWith(expandedProjectIds: expanded));
    });
  }

  static WorkspaceState _initial(WorkspaceCatalog catalog) =>
      WorkspaceState(catalog: catalog, activeChatId: catalog.personalChatId);

  final ChatRepository _personalRepository, _projectRepository;
  final bool enableDemoReceipts;
  final bool enableDemoReactions;
  final _chats = <String, ChatBloc>{};

  ChatBloc chatBloc(String id) {
    final chat = state.catalog.chat(id);
    if (chat == null || isClosed) throw ArgumentError('Unknown workspace chat');
    final repository = chat.isPersonal
        ? _personalRepository
        : _projectRepository;
    return _chats.putIfAbsent(
      id,
      () => ChatBloc(
        repository,
        chatId: id,
        enableDemoReactions:
            enableDemoReactions && repository.runtimeType == DemoChatRepository,
        receiptVerifier:
            enableDemoReceipts && repository.runtimeType == DemoChatRepository
            ? (repository as DemoChatRepository).outgoingReceiptVerifier
            : null,
      ),
    );
  }

  @override
  Future<void> close() async {
    // Deactivate event processing before closing exact per-chat state.
    await super.close();
    await Future.wait(_chats.values.map((bloc) => bloc.close()));
    _chats.clear();
  }
}
