import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/chat/domain/chat_repository.dart';
import 'package:familiar/features/chat/presentation/chat_bloc.dart';
import 'package:familiar/features/projects/data/demo_workspace_repository.dart';
import 'package:familiar/features/projects/domain/workspace.dart';
import 'package:familiar/features/projects/presentation/workspace_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class RecordingRepository implements ChatRepository {
  final ids = <String>[];
  final delegate = DemoChatRepository();
  @override
  Stream<TurnSnapshot> send({
    required String chatId,
    required String text,
    required String turnId,
    required ChatTurnMode mode,
  }) {
    ids.add(chatId);
    return delegate.send(
      chatId: chatId,
      text: text,
      turnId: turnId,
      mode: mode,
    );
  }

  @override
  Future<ProposalReceipt> decide({
    required ChatProposal proposal,
    required ProposalDecision decision,
  }) => delegate.decide(proposal: proposal, decision: decision);
}

void main() {
  const repository = DemoWorkspaceRepository(russian: false);
  test(
    'fixture catalogue has exact membership and real derived progress, no global context',
    () {
      final catalog = repository.load();
      expect(catalog.chat(catalog.personalChatId)!.isPersonal, isTrue);
      expect(
        catalog.chatsForProject('demo-project-library').map((chat) => chat.id),
        ['demo-library-reading', 'demo-library-review'],
      );
      expect(
        catalog.chatsForProject('demo-project-studio').map((chat) => chat.id),
        ['demo-studio-sketch', 'demo-studio-layout'],
      );
      expect(catalog.chatsForProject('foreign'), isEmpty);
      final library = catalog.project('demo-project-library')!;
      final studio = catalog.project('demo-project-studio')!;
      expect(library.progress, closeTo(2 / 3, .0001));
      expect(studio.progress, .25);
      expect(library.context.single.id, 'demo-library-fact-1');
      expect(studio.context.single.id, 'demo-studio-fact-1');
      expect(library.files.single.name, 'reading-list.md');
      expect(studio.files.single.name, 'sketch-notes.txt');
      expect(() => library.instructions.add('other'), throwsUnsupportedError);
    },
  );

  test('reject duplicate chat IDs and foreign project membership', () {
    final catalog = repository.load();
    for (final chats in [
      [...catalog.chats, catalog.chats.first],
      [
        ...catalog.chats,
        const WorkspaceChat(
          id: 'foreign-chat',
          title: 'Foreign',
          projectId: 'foreign',
        ),
      ],
      [
        ...catalog.chats,
        const WorkspaceChat(id: 'another-personal', title: 'Other'),
      ],
    ]) {
      expect(
        () => WorkspaceCatalog(
          projects: catalog.projects,
          chats: chats,
          personalChatId: catalog.personalChatId,
        ),
        throwsArgumentError,
      );
    }
  });

  test(
    'typed selections and collapse do not redirect, reject unknown IDs',
    () async {
      final workspace = WorkspaceBloc(
        repository,
        DemoChatRepository(),
        DemoChatRepository(),
      );
      addTearDown(workspace.close);
      expect(workspace.state.activeChatId, 'demo-personal');
      workspace.add(const WorkspaceProjectToggled('demo-project-library'));
      await pumpEventQueue();
      expect(workspace.state.expandedProjectIds, {'demo-project-library'});
      expect(workspace.state.activeChatId, 'demo-personal');
      workspace.add(const WorkspaceChatSelected('demo-library-review'));
      await pumpEventQueue();
      expect(workspace.state.activeChatId, 'demo-library-review');
      workspace.add(const WorkspaceProjectToggled('demo-project-library'));
      await pumpEventQueue();
      expect(workspace.state.expandedProjectIds, isEmpty);
      expect(workspace.state.activeChatId, 'demo-library-review');
      workspace.add(const WorkspaceChatSelected('foreign'));
      workspace.add(const WorkspaceProjectToggled('foreign'));
      await pumpEventQueue();
      expect(workspace.state.activeChatId, 'demo-library-review');
      expect(workspace.state.expandedProjectIds, isEmpty);
      expect(() => workspace.chatBloc('foreign'), throwsArgumentError);
    },
  );

  test(
    'per-chat messages and approval scopes stay isolated, personal transport not used for projects',
    () async {
      final personal = RecordingRepository(), projects = RecordingRepository();
      final workspace = WorkspaceBloc(repository, personal, projects);
      final personalChat = workspace.chatBloc('demo-personal');
      final reading = workspace.chatBloc('demo-library-reading');
      final review = workspace.chatBloc('demo-library-review');
      final studio = workspace.chatBloc('demo-studio-sketch');
      expect(
        identical(reading, workspace.chatBloc('demo-library-reading')),
        isTrue,
      );
      expect(identical(reading, review), isFalse);
      final done = reading.stream.firstWhere(
        (s) => !s.isSending && s.proposals.isNotEmpty,
      );
      reading.add(
        const ChatSubmitted('Draft', mode: ChatTurnMode.demoProposal),
      );
      final state = await done;
      final proposal = state.proposals.values.single.proposal;
      expect(proposal.chatId, 'demo-library-reading');
      for (final chat in [personalChat, review, studio]) {
        expect(chat.state.messages, isEmpty);
        expect(chat.state.proposals, isEmpty);
        chat.add(
          ChatProposalDecided(
            chatId: proposal.chatId,
            turnId: proposal.turnId,
            proposalId: proposal.id,
            decision: ProposalDecision.approve,
          ),
        );
      }
      await pumpEventQueue();
      expect(personal.ids, isEmpty);
      expect(projects.ids, ['demo-library-reading']);
      expect(reading.state.proposals.values.single.receipt, isNull);
      final approved = reading.stream.firstWhere(
        (s) => s.proposals.values.single.receipt != null,
      );
      reading.add(
        ChatProposalDecided(
          chatId: proposal.chatId,
          turnId: proposal.turnId,
          proposalId: proposal.id,
          decision: ProposalDecision.approve,
        ),
      );
      expect(
        (await approved).proposals.values.single.receipt!.chatId,
        'demo-library-reading',
      );
      await workspace.close();
      expect(reading.isClosed, isTrue);
      expect(review.isClosed, isTrue);
      expect(studio.isClosed, isTrue);
      expect(personalChat.isClosed, isTrue);
      final fresh = WorkspaceBloc(
        repository,
        RecordingRepository(),
        RecordingRepository(),
      );
      expect(fresh.state.activeChatId, 'demo-personal');
      expect(fresh.chatBloc('demo-library-reading').state.messages, isEmpty);
      await fresh.close();
    },
  );
}
