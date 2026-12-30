import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/chat_client_id.dart';
import '../domain/chat_repository.dart';

sealed class ChatEvent {
  const ChatEvent();
}

class ChatSubmitted extends ChatEvent {
  const ChatSubmitted(this.text, {this.mode = ChatTurnMode.message});
  final String text;
  final ChatTurnMode mode;
}

class ChatProposalDecided extends ChatEvent {
  const ChatProposalDecided({
    required this.chatId,
    required this.turnId,
    required this.proposalId,
    required this.decision,
  });
  final String chatId;
  final String turnId;
  final String proposalId;
  final ProposalDecision decision;
}

class ProposalView {
  const ProposalView(
    this.proposal, {
    this.receipt,
    this.attemptedDecision,
    this.isResolving = false,
    this.hasError = false,
  });

  final ChatProposal proposal;
  final ProposalReceipt? receipt;
  final ProposalDecision? attemptedDecision;
  final bool isResolving;
  final bool hasError;

  bool canDecide(ProposalDecision decision) =>
      // No live approval authority is implemented in this demo slice.
      proposal.isDemo &&
      receipt == null &&
      !isResolving &&
      (attemptedDecision == null || attemptedDecision == decision);
}

class ChatState {
  ChatState({
    List<ChatMessage> messages = const [],
    Map<String, ProposalView> proposals = const {},
    this.isSending = false,
    this.error = false,
    this.failure,
  }) : messages = List.unmodifiable(messages),
       proposals = Map.unmodifiable(proposals);

  final List<ChatMessage> messages;
  final Map<String, ProposalView> proposals;
  final bool isSending;
  final bool error;
  final ChatFailure? failure;

  bool get isBusy => isSending || proposals.values.any((p) => p.isResolving);

  ChatState copyWith({
    List<ChatMessage>? messages,
    Map<String, ProposalView>? proposals,
    bool? isSending,
    bool? error,
    ChatFailure? failure,
    bool clearFailure = false,
  }) => ChatState(
    messages: messages ?? this.messages,
    proposals: proposals ?? this.proposals,
    isSending: isSending ?? this.isSending,
    error: error ?? this.error,
    failure: clearFailure ? null : failure ?? this.failure,
  );
}

class ChatBloc extends Bloc<ChatEvent, ChatState> {
  ChatBloc(this._repository, {this.chatId = 'demo-personal'})
    : super(ChatState()) {
    on<ChatSubmitted>(_submit);
    on<ChatProposalDecided>(_decide);
  }

  final ChatRepository _repository;
  final String chatId;

  Future<void> _submit(ChatSubmitted event, Emitter<ChatState> emit) async {
    final text = event.text.trim();
    if (text.isEmpty || state.isBusy) return;
    final id = newChatClientId();
    final prior = [...state.messages];
    final priorProposals = {...state.proposals};
    final priorIds = prior.map((message) => message.id).toSet();
    final user = ChatMessage(
      id: '$id:user',
      role: MessageRole.user,
      text: text,
      state: ChatDeliveryState.queued,
    );
    final byId = <String, ChatMessage>{
      for (final message in prior) message.id: message,
      user.id: user,
    };
    emit(
      state.copyWith(
        messages: byId.values.toList(),
        isSending: true,
        error: false,
        clearFailure: true,
      ),
    );
    var completed = false;
    String? acceptedUserId;
    try {
      await for (final snapshot in _repository.send(
        chatId: chatId,
        text: text,
        turnId: id,
        mode: event.mode,
      )) {
        if (snapshot.chatId != chatId || snapshot.turnId != id) continue;
        if (snapshot.messages.any((message) => priorIds.contains(message.id))) {
          throw const ChatFailure(ChatFailureKind.protocol);
        }
        final nextAccepted = snapshot.acceptedUserMessageId;
        if ((acceptedUserId != null && nextAccepted != acceptedUserId) ||
            (nextAccepted != null &&
                (priorIds.contains(nextAccepted) ||
                    !snapshot.messages.any(
                      (message) =>
                          message.id == nextAccepted &&
                          message.role == MessageRole.user,
                    )))) {
          throw const ChatFailure(ChatFailureKind.protocol);
        }
        acceptedUserId = nextAccepted;
        final current = <String, ChatMessage>{
          if (acceptedUserId == null) user.id: user,
          for (final message in snapshot.messages)
            if (!priorIds.contains(message.id) &&
                (acceptedUserId == null ||
                    acceptedUserId == user.id ||
                    message.id != user.id))
              message.id: message,
        };
        final next = [...prior, ...current.values];
        final proposals = {...priorProposals};
        // Expose actions only when the final, complete material is available.
        if (snapshot.isFinal &&
            (snapshot.state == null ||
                snapshot.state == ChatDeliveryState.complete)) {
          for (final proposal in snapshot.proposals) {
            if (proposal.id.isEmpty ||
                proposal.chatId != chatId ||
                proposal.turnId != id ||
                proposals.containsKey(proposal.id) ||
                current[proposal.messageId]?.role != MessageRole.assistant) {
              continue;
            }
            proposals[proposal.id] = ProposalView(proposal);
          }
        }
        emit(
          state.copyWith(
            messages: next,
            proposals: proposals,
            isSending: !snapshot.isFinal,
            error: snapshot.state == ChatDeliveryState.failed,
            failure: snapshot.state == ChatDeliveryState.failed
                ? const ChatFailure(ChatFailureKind.generation)
                : null,
          ),
        );
        if (snapshot.isFinal) {
          completed = true;
          break;
        }
      }
      if (!completed) {
        emit(
          state.copyWith(
            isSending: false,
            error: true,
            failure: const ChatFailure(ChatFailureKind.protocol),
          ),
        );
      }
    } on ChatFailure catch (failure) {
      emit(state.copyWith(isSending: false, error: true, failure: failure));
    } catch (_) {
      emit(
        state.copyWith(
          isSending: false,
          error: true,
          failure: const ChatFailure(ChatFailureKind.protocol),
        ),
      );
    }
  }

  Future<void> _decide(
    ChatProposalDecided event,
    Emitter<ChatState> emit,
  ) async {
    if (event.chatId != chatId || state.isBusy) return;
    final view = state.proposals[event.proposalId];
    if (view == null ||
        event.turnId != view.proposal.turnId ||
        !view.canDecide(event.decision)) {
      return;
    }

    void update(ProposalView value) => emit(
      state.copyWith(proposals: {...state.proposals, event.proposalId: value}),
    );

    update(
      ProposalView(
        view.proposal,
        isResolving: true,
        attemptedDecision: event.decision,
      ),
    );
    try {
      final receipt = await _repository.decide(
        proposal: view.proposal,
        decision: event.decision,
      );
      if (!receipt.matches(view.proposal, event.decision)) {
        throw StateError('Unverified proposal receipt');
      }
      update(ProposalView(view.proposal, receipt: receipt));
    } catch (_) {
      // A timeout may already have reached the server. Retain the selected
      // decision for safe same-decision retry rather than offering its opposite.
      update(
        ProposalView(
          view.proposal,
          attemptedDecision: event.decision,
          hasError: true,
        ),
      );
    }
  }
}
