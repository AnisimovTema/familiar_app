import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/chat_client_id.dart';
import '../domain/chat_repository.dart';
import '../domain/outgoing_receipt.dart';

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

/// Local demo choice only. It never writes a proposal decision, receipt,
/// remote reaction, or anything into a model prompt.
enum DemoReactionAuthor { owner, assistantFixture }

enum DemoReactionEmoji { like, heart, laugh, surprised, sad, dislike }

class DemoMessageReactions {
  const DemoMessageReactions({
    this.owner,
    this.assistantFixture,
    this.revision = 0,
  });
  final DemoReactionEmoji? owner, assistantFixture;
  final int revision;

  DemoMessageReactions choose(
    DemoReactionAuthor author,
    DemoReactionEmoji? emoji,
  ) => DemoMessageReactions(
    owner: author == DemoReactionAuthor.owner ? emoji : owner,
    assistantFixture: author == DemoReactionAuthor.assistantFixture
        ? emoji
        : assistantFixture,
    revision: revision + 1,
  );
}

class ChatDemoReactionSelected extends ChatEvent {
  const ChatDemoReactionSelected({
    required this.chatId,
    required this.message,
    required this.expectedRevision,
    required this.author,
    required this.emoji,
  });
  final String chatId;
  final ChatMessage message;
  final int expectedRevision;
  final DemoReactionAuthor author;
  final DemoReactionEmoji? emoji;
}

/// Future authenticated transport may observe an already-recorded receipt
/// after generation ends; this is never a new acknowledgement write. The
/// trusted verifier must enforce terminal/expiry and recipient rules.
class ChatReceiptObserved extends ChatEvent {
  const ChatReceiptObserved(this.evidence);
  final OutgoingReceiptEvidence evidence;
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
    Map<String, OutgoingStatus> outgoing = const {},
    Map<String, DemoMessageReactions> demoReactions = const {},
    this.isSending = false,
    this.error = false,
    this.failure,
  }) : messages = List.unmodifiable(messages),
       proposals = Map.unmodifiable(proposals),
       outgoing = Map.unmodifiable(outgoing),
       demoReactions = Map.unmodifiable(demoReactions);

  final List<ChatMessage> messages;
  final Map<String, ProposalView> proposals;
  final Map<String, OutgoingStatus> outgoing;
  final Map<String, DemoMessageReactions> demoReactions;
  final bool isSending;
  final bool error;
  final ChatFailure? failure;

  bool get isBusy => isSending || proposals.values.any((p) => p.isResolving);

  ChatState copyWith({
    List<ChatMessage>? messages,
    Map<String, ProposalView>? proposals,
    Map<String, OutgoingStatus>? outgoing,
    Map<String, DemoMessageReactions>? demoReactions,
    bool? isSending,
    bool? error,
    ChatFailure? failure,
    bool clearFailure = false,
  }) => ChatState(
    messages: messages ?? this.messages,
    proposals: proposals ?? this.proposals,
    outgoing: outgoing ?? this.outgoing,
    demoReactions: demoReactions ?? this.demoReactions,
    isSending: isSending ?? this.isSending,
    error: error ?? this.error,
    failure: clearFailure ? null : failure ?? this.failure,
  );
}

class ChatBloc extends Bloc<ChatEvent, ChatState> {
  ChatBloc(
    this._repository, {
    this.chatId = 'demo-personal',
    this.receiptVerifier,
    this.enableDemoReactions = false,
  }) : super(ChatState()) {
    on<ChatSubmitted>(_submit);
    on<ChatProposalDecided>(_decide);
    on<ChatReceiptObserved>(_observeReceipt);
    on<ChatDemoReactionSelected>(_chooseDemoReaction);
  }

  final ChatRepository _repository;
  final String chatId;
  final OutgoingReceiptVerifier? receiptVerifier;
  final bool enableDemoReactions;

  void _chooseDemoReaction(
    ChatDemoReactionSelected event,
    Emitter<ChatState> emit,
  ) {
    if (_closing ||
        !enableDemoReactions ||
        event.chatId != chatId ||
        !state.messages.any((row) => identical(row, event.message))) {
      return;
    }
    final current = state.demoReactions[event.message.id];
    if (current == null || current.revision != event.expectedRevision) return;
    final previous = event.author == DemoReactionAuthor.owner
        ? current.owner
        : current.assistantFixture;
    if (previous == event.emoji) return;
    emit(
      state.copyWith(
        demoReactions: {
          ...state.demoReactions,
          event.message.id: current.choose(event.author, event.emoji),
        },
      ),
    );
  }

  final _receiptLedgers = <String, OutgoingReceiptLedger>{};
  // Retain identities from valid snapshots for the lifetime of this chat,
  // including retired optimistic rows or partial rows no longer visible.
  final _seenMessageIds = <String>{};
  bool _closing = false;
  Map<String, OutgoingStatus> _outgoingStatuses() => {
    for (final ledger in _receiptLedgers.values) ledger.rowId: ledger.status,
  };

  void _observeReceipt(ChatReceiptObserved event, Emitter<ChatState> emit) {
    if (_closing || event.evidence.chatId != chatId) return;
    final ledger = _receiptLedgers[event.evidence.turnId];
    if (ledger == null) return;
    final next = ledger.observe(event.evidence, receiptVerifier);
    if (identical(next, ledger)) return;
    _receiptLedgers[event.evidence.turnId] = next;
    emit(state.copyWith(outgoing: _outgoingStatuses()));
  }

  void _finishReceipt(String id, {bool explicitSendFailure = false}) {
    final ledger = _receiptLedgers[id];
    if (ledger != null) {
      _receiptLedgers[id] = ledger.finish(
        explicitSendFailure: explicitSendFailure,
      );
    }
  }

  bool _definitiveSendFailure(ChatFailureKind kind) => switch (kind) {
    ChatFailureKind.invalidRequest ||
    ChatFailureKind.unauthorized ||
    ChatFailureKind.forbidden ||
    ChatFailureKind.notFound ||
    ChatFailureKind.unsupported => true,
    _ => false,
  };

  @override
  Future<void> close() {
    _closing = true;
    _receiptLedgers.clear();
    _seenMessageIds.clear();
    return super.close();
  }

  Future<void> _submit(ChatSubmitted event, Emitter<ChatState> emit) async {
    final text = event.text.trim();
    if (_closing || text.isEmpty || state.isBusy) return;
    final id = newChatClientId();
    final prior = [...state.messages];
    final priorProposals = {...state.proposals};
    final priorIds = {
      ..._seenMessageIds,
      ...prior.map((message) => message.id),
    };
    final user = ChatMessage(
      id: '$id:user',
      role: MessageRole.user,
      text: text,
      state: ChatDeliveryState.queued,
    );
    if (priorIds.contains(user.id) || _receiptLedgers.containsKey(id)) return;
    _seenMessageIds.add(user.id);
    final roles = <String, MessageRole>{user.id: MessageRole.user};
    _receiptLedgers[id] = OutgoingReceiptLedger.start(
      chatId: chatId,
      turnId: id,
      optimisticId: user.id,
      text: text,
      verifier: receiptVerifier,
    );
    final byId = <String, ChatMessage>{
      for (final message in prior) message.id: message,
      user.id: user,
    };
    emit(
      state.copyWith(
        messages: byId.values.toList(),
        outgoing: _outgoingStatuses(),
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
        if (_closing || emit.isDone) return;
        if (snapshot.chatId != chatId || snapshot.turnId != id) continue;
        // Validate the entire incoming snapshot before any row binding, receipt
        // verification, reaction eligibility or proposal publication. A Map
        // would otherwise silently let the last duplicate overwrite a role.
        final nextAccepted = snapshot.acceptedUserMessageId;
        final incoming = <String, ChatMessage>{};
        for (final message in snapshot.messages) {
          final priorRole = roles[message.id];
          if (message.id.isEmpty ||
              message.id.length > 128 ||
              priorIds.contains(message.id) ||
              incoming.containsKey(message.id) ||
              (priorRole != null && priorRole != message.role) ||
              (message.role == MessageRole.user &&
                  (message.text != text ||
                      (message.id != user.id && message.id != nextAccepted)))) {
            throw const ChatFailure(ChatFailureKind.protocol);
          }
          incoming[message.id] = message;
        }
        if ((acceptedUserId != null && nextAccepted != acceptedUserId) ||
            (nextAccepted != null &&
                incoming[nextAccepted]?.role != MessageRole.user)) {
          throw const ChatFailure(ChatFailureKind.protocol);
        }
        acceptedUserId = nextAccepted;
        for (final message in incoming.values) {
          roles[message.id] = message.role;
        }
        _seenMessageIds.addAll(incoming.keys);
        var ledger = _receiptLedgers[id]!;
        if (nextAccepted != null) {
          ledger = ledger.bindPersistedRow(nextAccepted);
        }
        for (final evidence in snapshot.outgoingReceipts) {
          ledger = ledger.observe(evidence, receiptVerifier);
        }
        if (snapshot.isFinal) ledger = ledger.finish();
        _receiptLedgers[id] = ledger;
        final current = <String, ChatMessage>{
          if (acceptedUserId == null) user.id: user,
          for (final message in incoming.values)
            if (acceptedUserId == null ||
                acceptedUserId == user.id ||
                message.id != user.id)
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
        final reactions = {...state.demoReactions};
        if (enableDemoReactions &&
            snapshot.isFinal &&
            (snapshot.state == null ||
                snapshot.state == ChatDeliveryState.complete)) {
          for (final message in current.values) {
            if (message.state == ChatDeliveryState.complete &&
                (message.role == MessageRole.assistant ||
                    message.id == acceptedUserId)) {
              reactions.putIfAbsent(
                message.id,
                () => const DemoMessageReactions(),
              );
            }
          }
        }
        emit(
          state.copyWith(
            messages: next,
            demoReactions: reactions,
            outgoing: _outgoingStatuses(),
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
      if (_closing || emit.isDone) return;
      if (!completed) {
        _finishReceipt(id);
        emit(
          state.copyWith(
            isSending: false,
            outgoing: _outgoingStatuses(),
            error: true,
            failure: const ChatFailure(ChatFailureKind.protocol),
          ),
        );
      }
    } on ChatFailure catch (failure) {
      if (_closing || emit.isDone) return;
      _finishReceipt(
        id,
        explicitSendFailure: _definitiveSendFailure(failure.kind),
      );
      emit(
        state.copyWith(
          isSending: false,
          outgoing: _outgoingStatuses(),
          error: true,
          failure: failure,
        ),
      );
    } catch (_) {
      if (_closing || emit.isDone) return;
      _finishReceipt(id);
      emit(
        state.copyWith(
          isSending: false,
          outgoing: _outgoingStatuses(),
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
