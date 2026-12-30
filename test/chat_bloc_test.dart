import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/chat/domain/chat_repository.dart';
import 'package:familiar/features/chat/presentation/chat_bloc.dart';

class _Repository implements ChatRepository {
  final decisionCalls = <ProposalDecision>[];
  bool failReceipt = false;
  bool isDemo = true;
  Completer<void>? decisionGate;

  @override
  Stream<TurnSnapshot> send({
    required String chatId,
    required String text,
    required String turnId,
    required ChatTurnMode mode,
  }) async* {
    final user = ChatMessage(
      id: '$turnId:user',
      role: MessageRole.user,
      text: text,
    );
    const wrong = ChatMessage(
      id: 'foreign',
      role: MessageRole.assistant,
      text: 'wrong',
    );
    ChatMessage assistant(String text) => ChatMessage(
      id: '$turnId:assistant',
      role: MessageRole.assistant,
      text: text,
    );
    final proposal = ChatProposal(
      id: '$turnId:prop',
      chatId: chatId,
      turnId: turnId,
      messageId: '$turnId:assistant',
      title: 'Preview',
      details: 'Demo only',
      isDemo: isDemo,
    );
    yield TurnSnapshot(
      chatId: 'other-chat',
      turnId: turnId,
      messages: const [wrong],
      isFinal: true,
    );
    yield TurnSnapshot(
      chatId: chatId,
      turnId: 'other-turn',
      messages: const [wrong],
      isFinal: true,
    );
    yield TurnSnapshot(
      chatId: chatId,
      turnId: turnId,
      messages: [user, assistant('partial')],
      proposals: [proposal],
      isFinal: false,
    );
    yield TurnSnapshot(
      chatId: chatId,
      turnId: turnId,
      messages: [user, assistant('complete')],
      proposals: mode == ChatTurnMode.demoProposal
          ? [
              proposal,
              ChatProposal(
                id: 'foreign-prop',
                chatId: 'different',
                turnId: turnId,
                messageId: assistant('complete').id,
                title: 'Untrusted',
                details: 'Wrong chat',
                isDemo: true,
              ),
            ]
          : [],
      isFinal: true,
    );
  }

  @override
  Future<ProposalReceipt> decide({
    required ChatProposal proposal,
    required ProposalDecision decision,
  }) async {
    decisionCalls.add(decision);
    await decisionGate?.future;
    return ProposalReceipt(
      id: 'receipt',
      chatId: failReceipt ? 'wrong-chat' : proposal.chatId,
      turnId: proposal.turnId,
      proposalId: proposal.id,
      decision: decision,
      isDemo: true,
    );
  }
}

Future<ProposalView> _openProposal(ChatBloc bloc) async {
  final next = bloc.stream.firstWhere(
    (s) => !s.isSending && s.proposals.isNotEmpty,
  );
  bloc.add(const ChatSubmitted('preview', mode: ChatTurnMode.demoProposal));
  return (await next).proposals.values.single;
}

ChatProposalDecided _decide(
  ProposalView view,
  ProposalDecision decision, {
  String? chatId,
  String? turnId,
}) => ChatProposalDecided(
  chatId: chatId ?? view.proposal.chatId,
  turnId: turnId ?? view.proposal.turnId,
  proposalId: view.proposal.id,
  decision: decision,
);

void main() {
  test(
    'merges snapshots by stable ID, ignores different chats/turns and preserves prior turns',
    () async {
      final bloc = ChatBloc(_Repository());
      addTearDown(bloc.close);
      final first = bloc.stream.firstWhere(
        (s) => !s.isSending && s.messages.isNotEmpty,
      );
      bloc.add(const ChatSubmitted('first'));
      final a = await first;
      expect(a.messages.map((e) => e.text), ['first', 'complete']);
      final second = bloc.stream.firstWhere(
        (s) => !s.isSending && s.messages.length == 4,
      );
      bloc.add(const ChatSubmitted('second'));
      final b = await second;
      expect(b.messages.map((e) => e.text), [
        'first',
        'complete',
        'second',
        'complete',
      ]);
    },
  );

  test(
    'only final in-scope proposals appear; submitting does not decide',
    () async {
      final repository = _Repository();
      final bloc = ChatBloc(repository);
      addTearDown(bloc.close);
      final seen = <ChatState>[];
      final subscription = bloc.stream.listen(seen.add);
      addTearDown(subscription.cancel);
      final view = await _openProposal(bloc);
      expect(
        seen.where((s) => s.isSending).every((s) => s.proposals.isEmpty),
        isTrue,
      );
      expect(bloc.state.proposals.keys, [view.proposal.id]);
      expect(view.receipt, isNull);
      expect(repository.decisionCalls, isEmpty);
    },
  );

  test(
    'rejects wrong scope and delivers one approval receipt even with duplicate taps',
    () async {
      final repository = _Repository()..decisionGate = Completer<void>();
      final bloc = ChatBloc(repository);
      addTearDown(bloc.close);
      final view = await _openProposal(bloc);
      bloc.add(_decide(view, ProposalDecision.approve, chatId: 'other-chat'));
      bloc.add(_decide(view, ProposalDecision.approve, turnId: 'other-turn'));
      await Future<void>.delayed(Duration.zero);
      expect(repository.decisionCalls, isEmpty);
      final pending = bloc.stream.firstWhere((s) => s.isBusy);
      bloc.add(_decide(view, ProposalDecision.approve));
      await pending;
      bloc.add(_decide(view, ProposalDecision.approve));
      bloc.add(_decide(view, ProposalDecision.reject));
      await Future<void>.delayed(Duration.zero);
      expect(repository.decisionCalls, [ProposalDecision.approve]);
      final resolved = bloc.stream.firstWhere(
        (s) => s.proposals[view.proposal.id]?.receipt != null,
      );
      repository.decisionGate!.complete();
      final state = await resolved;
      expect(
        state.proposals[view.proposal.id]?.receipt?.decision,
        ProposalDecision.approve,
      );
      bloc.add(_decide(view, ProposalDecision.reject));
      await Future<void>.delayed(Duration.zero);
      expect(repository.decisionCalls, [ProposalDecision.approve]);
      final followup = bloc.stream.firstWhere(
        (s) => !s.isBusy && s.messages.length == 4,
      );
      bloc.add(const ChatSubmitted('follow up'));
      expect(
        (await followup).proposals[view.proposal.id]?.receipt?.decision,
        ProposalDecision.approve,
      );
    },
  );

  test(
    'unverified receipt is not success; only the same decision can be retried',
    () async {
      final repository = _Repository()..failReceipt = true;
      final bloc = ChatBloc(repository);
      addTearDown(bloc.close);
      final view = await _openProposal(bloc);
      final failed = bloc.stream.firstWhere(
        (s) => s.proposals[view.proposal.id]?.hasError == true,
      );
      bloc.add(_decide(view, ProposalDecision.reject));
      final failedView = (await failed).proposals[view.proposal.id]!;
      expect(failedView.receipt, isNull);
      expect(failedView.canDecide(ProposalDecision.reject), isTrue);
      expect(failedView.canDecide(ProposalDecision.approve), isFalse);
      bloc.add(_decide(view, ProposalDecision.approve));
      await Future<void>.delayed(Duration.zero);
      expect(repository.decisionCalls, [ProposalDecision.reject]);
      repository.failReceipt = false;
      final resolved = bloc.stream.firstWhere(
        (s) => s.proposals[view.proposal.id]?.receipt != null,
      );
      bloc.add(_decide(view, ProposalDecision.reject));
      expect(
        (await resolved).proposals[view.proposal.id]?.receipt?.decision,
        ProposalDecision.reject,
      );
      expect(repository.decisionCalls, [
        ProposalDecision.reject,
        ProposalDecision.reject,
      ]);
    },
  );

  test('live proposals cannot be decided through this demo client', () async {
    final repository = _Repository()..isDemo = false;
    final bloc = ChatBloc(repository);
    addTearDown(bloc.close);
    final view = await _openProposal(bloc);
    expect(view.canDecide(ProposalDecision.approve), isFalse);
    expect(view.canDecide(ProposalDecision.reject), isFalse);
    bloc.add(_decide(view, ProposalDecision.approve));
    bloc.add(_decide(view, ProposalDecision.reject));
    await Future<void>.delayed(Duration.zero);
    expect(repository.decisionCalls, isEmpty);
  });
  test(
    'demo repository is idempotent and never accepts a modified proposal',
    () async {
      final repository = DemoChatRepository();
      final snapshot = await repository
          .send(
            chatId: 'demo-chat',
            text: 'preview',
            turnId: 'demo-turn',
            mode: ChatTurnMode.demoProposal,
          )
          .last;
      final proposal = snapshot.proposals.single;
      final first = await repository.decide(
        proposal: proposal,
        decision: ProposalDecision.reject,
      );
      final duplicate = await repository.decide(
        proposal: proposal,
        decision: ProposalDecision.reject,
      );
      expect(duplicate, same(first));
      expect(first.matches(proposal, ProposalDecision.reject), isTrue);
      await expectLater(
        repository.decide(
          proposal: proposal,
          decision: ProposalDecision.approve,
        ),
        throwsStateError,
      );
      await expectLater(
        repository.decide(
          proposal: ChatProposal(
            id: proposal.id,
            chatId: proposal.chatId,
            turnId: proposal.turnId,
            messageId: proposal.messageId,
            title: proposal.title,
            details: 'Modified',
            isDemo: true,
          ),
          decision: ProposalDecision.reject,
        ),
        throwsStateError,
      );
    },
  );
}
