import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_editorial.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/chat_repository.dart';
import '../domain/outgoing_receipt.dart';
import 'outgoing_receipt_mark.dart';
import 'chat_bloc.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    this.title,
    this.projectTitle,
    this.leading,
    this.voicePanel,
    this.onReviewExactPlan,
    super.key,
  });
  final String? title, projectTitle;
  final Widget? leading, voicePanel;
  final VoidCallback? onReviewExactPlan;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  bool _demoToolsOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty || context.read<ChatBloc>().state.isBusy) return;
    context.read<ChatBloc>().add(ChatSubmitted(text));
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    return BlocConsumer<ChatBloc, ChatState>(
      listenWhen: (previous, current) =>
          previous.messages.length != current.messages.length,
      listener: (_, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scrollController.hasClients) return;
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        });
      },
      builder: (context, state) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Fixed conversational chrome can consume the whole viewport on
              // short displays at accessibility text sizes. Keep all controls
              // reachable through scrolling rather than clipping or shrinking text.
              final scaledBody = MediaQuery.textScalerOf(context).scale(14);
              final scrollChrome =
                  scaledBody > 22 ||
                  constraints.maxHeight < 320 ||
                  (scaledBody >= 18 && constraints.maxHeight < 600) ||
                  (scaledBody >= 20 &&
                      constraints.maxWidth < 440 &&
                      constraints.maxHeight < 650);
              final messages = state.messages.isEmpty && !state.isBusy
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FamiliarIcon(
                              FamiliarGlyph.chatBubbleOutline,
                              size: 28,
                              color: FamiliarEditorialTheme.of(context)
                                  .secondary,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              ru ? 'Начните разговор' : 'Start a conversation',
                              key: const Key('chatEmptyHint'),
                              style: FamiliarEditorialType.section(context),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ru
                                  ? 'Напишите сообщение или попробуйте демо-голос.'
                                  : 'Write a message or try the voice demo.',
                              style: FamiliarEditorialType.secondary(context),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount: state.messages.length,
                      itemBuilder: (_, index) {
                        final message = state.messages[index];
                        final isUser = message.role == MessageRole.user;
                        final proposals = state.proposals.values.where(
                          (view) => view.proposal.messageId == message.id,
                        );
                        return Column(
                          crossAxisAlignment: isUser
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: isUser
                                  ? ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 520,
                                      ),
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: FamiliarEditorialTheme.of(
                                            context,
                                          ).selection,
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 10,
                                          ),
                                          child: _MessageContent(
                                            message: message,
                                            outgoing:
                                                state.outgoing[message.id],
                                          ),
                                        ),
                                      ),
                                    )
                                  : Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: _MessageContent(message: message),
                                    ),
                            ),
                            for (final view in proposals)
                              _ProposalCard(
                                key: ValueKey(view.proposal.id),
                                view: view,
                                isBusy: state.isBusy,
                              ),
                          ],
                        );
                      },
                    );
              final content = Column(
                mainAxisSize: scrollChrome
                    ? MainAxisSize.min
                    : MainAxisSize.max,
                children: [
                  FamiliarTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    leading: widget.leading,
                    trailing: Semantics(
                      expanded: _demoToolsOpen,
                      child: FamiliarIconButton(
                        key: const Key('chatDemoTools'),
                        tooltip: ru ? 'Демо-инструменты' : 'Demo tools',
                        icon: const FamiliarIcon(FamiliarGlyph.tune),
                        onPressed: () =>
                            setState(() => _demoToolsOpen = !_demoToolsOpen),
                      ),
                    ),
                    isThreeLine: widget.projectTitle != null,
                    title: Text(
                      widget.title ?? (ru ? 'Личный чат' : 'Personal chat'),
                      style: FamiliarEditorialType.detail(context),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.projectTitle != null)
                          Text(
                            widget.projectTitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        Text(
                          ru
                              ? 'Демо — без подключения к ядру'
                              : 'Demo — not connected to Core',
                        ),
                      ],
                    ),
                  ),
                  if (_demoToolsOpen)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Wrap(
                          spacing: 4,
                          children: [
                            FamiliarTextButton.icon(
                              key: const Key('demoProposal'),
                              onPressed: state.isBusy
                                  ? null
                                  : () => context.read<ChatBloc>().add(
                                      ChatSubmitted(
                                        ru
                                            ? 'Показать пример действия'
                                            : 'Preview an action',
                                        mode: ChatTurnMode.demoProposal,
                                      ),
                                    ),
                              icon: const FamiliarIcon(
                                FamiliarGlyph.autoAwesomeOutlined,
                                size: 18,
                              ),
                              label: Text(ru ? 'Демо действия' : 'Demo action'),
                            ),
                            if (widget.onReviewExactPlan != null)
                              FamiliarTextButton.icon(
                                key: const Key('exactPlanDemo'),
                                onPressed: widget.onReviewExactPlan,
                                icon: const FamiliarIcon(
                                  FamiliarGlyph.factCheckOutlined,
                                  size: 18,
                                ),
                                label: Text(ru ? 'Точный план' : 'Exact plan'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (scrollChrome)
                    SizedBox(
                      height: (constraints.maxHeight * .42).clamp(180.0, 360.0),
                      child: messages,
                    )
                  else
                    Expanded(child: messages),
                  if (state.isSending) const FamiliarLinearProgress(),
                  if (state.error)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(_failureText(state.failure, ru)),
                    ),
                  _ChatComposer(
                    controller: _controller,
                    isBusy: state.isBusy,
                    onSend: _send,
                    voicePanel: widget.voicePanel,
                  ),
                ],
              );
              return scrollChrome
                  ? SingleChildScrollView(child: content)
                  : content;
            },
          ),
        ),
      ),
    );
  }
}

/// Keep input and implemented voice controls in one surface. The voice widget
/// retains its identity through text edits, IME resizing and voice phases.
class _ChatComposer extends StatefulWidget {
  const _ChatComposer({
    required this.controller,
    required this.isBusy,
    required this.onSend,
    this.voicePanel,
  });
  final TextEditingController controller;
  final bool isBusy;
  final VoidCallback onSend;
  final Widget? voicePanel;

  @override
  State<_ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<_ChatComposer> {
  bool _inputFocused = false;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final palette = FamiliarEditorialTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
      child: Container(
        key: const Key('chatComposerFocus'),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: _inputFocused ? palette.accent : Colors.transparent,
            width: 2,
          ),
        ),
        child: FamiliarEditorialSurface(
          key: const Key('chatComposer'),
          radius: 24,
          padding: const EdgeInsets.all(4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onFocusChange: (focused) {
                  if (mounted && focused != _inputFocused) {
                    setState(() => _inputFocused = focused);
                  }
                },
                child: FamiliarTextField(
                  key: const Key('chatInput'),
                  controller: widget.controller,
                  decoration: InputDecoration(
                    hintText: ru ? 'Сообщение' : 'Message',
                    border: InputBorder.none,
                  ),
                  externalFocusChrome: true,
                  style: FamiliarEditorialType.body(context),
                  keyboardType: TextInputType.multiline,
                  minLines: 1,
                  maxLines: 4,
                  // Newline is editing, not submission; only the explicit
                  // send control commits this draft.
                  textInputAction: TextInputAction.newline,
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: widget.voicePanel ?? const SizedBox.shrink()),
                  const SizedBox(width: 4),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: widget.controller,
                    builder: (context, value, _) {
                      final active =
                          value.text.trim().isNotEmpty && !widget.isBusy;
                      return FamiliarPressable(
                        key: const Key('chatSend'),
                        tooltip: ru ? 'Отправить' : 'Send',
                        onPressed: active ? widget.onSend : null,
                        fill: active ? palette.accent : palette.selection,
                        foreground: active
                            ? palette.surface
                            : palette.secondary,
                        radius: 16,
                        padding: const EdgeInsets.all(10),
                        minimumSize: const Size(48, 48),
                        child: const FamiliarIcon(FamiliarGlyph.arrowUpward),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageContent extends StatelessWidget {
  const _MessageContent({required this.message, this.outgoing});
  final ChatMessage message;
  final OutgoingStatus? outgoing;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final isUser = message.role == MessageRole.user;
    final label = switch (message.state) {
      ChatDeliveryState.complete => null,
      ChatDeliveryState.queued => ru ? 'Ожидание' : 'Queued',
      ChatDeliveryState.running => ru ? 'Генерация' : 'Generating',
      ChatDeliveryState.partial => ru ? 'Частичный ответ' : 'Partial response',
      ChatDeliveryState.interrupted => ru ? 'Прервано' : 'Interrupted',
      ChatDeliveryState.failed => ru ? 'Ошибка генерации' : 'Generation failed',
    };
    return Column(
      crossAxisAlignment: isUser
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (message.text.isNotEmpty)
          Text(message.text, style: FamiliarEditorialType.body(context)),
        if (isUser) ...[
          const SizedBox(height: 4),
          OutgoingReceiptMark(
            key: Key('chatReceipt:${message.id}'),
            status:
                outgoing ?? const OutgoingStatus(OutgoingStatusKind.unknown),
          ),
        ] else if (label != null)
          Text(label, style: FamiliarEditorialType.meta(context)),
      ],
    );
  }
}

String _failureText(ChatFailure? failure, bool ru) => switch (failure?.kind) {
  ChatFailureKind.network || ChatFailureKind.timeout =>
    ru
        ? 'Нет ответа. Запрос мог уже поступить.'
        : 'No response. The request may already have arrived.',
  ChatFailureKind.unauthorized || ChatFailureKind.forbidden =>
    ru ? 'Доступ не подтверждён.' : 'Access has not been authorized.',
  ChatFailureKind.rateLimited =>
    ru ? 'Слишком много запросов.' : 'Too many requests.',
  ChatFailureKind.conflict =>
    ru ? 'Конфликт запроса или чат занят.' : 'Request conflict or chat busy.',
  ChatFailureKind.unavailable => ru ? 'Ядро недоступно.' : 'Core unavailable.',
  ChatFailureKind.notFound =>
    ru ? 'Чат или сообщение недоступно.' : 'Chat or turn unavailable.',
  ChatFailureKind.invalidRequest =>
    ru ? 'Некорректный запрос.' : 'Invalid request.',
  ChatFailureKind.unsupported =>
    ru ? 'Действие пока недоступно.' : 'Action unavailable.',
  ChatFailureKind.protocol =>
    ru ? 'Непроверенный ответ сервера.' : 'Unverified server response.',
  _ => ru ? 'Не удалось получить ответ.' : 'Could not receive a response.',
};

class _ProposalCard extends StatelessWidget {
  const _ProposalCard({required this.view, required this.isBusy, super.key});

  final ProposalView view;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final scheme = Theme.of(context).colorScheme;
    final proposal = view.proposal;
    final receipt = view.receipt;

    void decide(ProposalDecision decision) {
      context.read<ChatBloc>().add(
        ChatProposalDecided(
          chatId: proposal.chatId,
          turnId: proposal.turnId,
          proposalId: proposal.id,
          decision: decision,
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: FamiliarEditorialSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              proposal.isDemo
                  ? (ru ? 'ПРЕДЛОЖЕНИЕ · ДЕМО' : 'PROPOSAL · DEMO')
                  : (ru ? 'ПРЕДЛОЖЕНИЕ' : 'PROPOSAL'),
              style: FamiliarEditorialType.meta(context)
                  .copyWith(color: FamiliarEditorialTheme.of(context).accent),
            ),
            const SizedBox(height: 8),
            Text(proposal.title, style: FamiliarEditorialType.section(context)),
            Text(proposal.details, style: FamiliarEditorialType.body(context)),
            const SizedBox(height: 12),
            if (receipt != null)
              Semantics(
                liveRegion: true,
                child: Row(
                  key: Key('proposalReceipt:${proposal.id}'),
                  children: [
                    FamiliarIcon(
                      receipt.decision == ProposalDecision.approve
                          ? FamiliarGlyph.checkCircleOutline
                          : FamiliarGlyph.cancelOutlined,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        receipt.decision == ProposalDecision.approve
                            ? (ru ? 'Демо: подтверждено' : 'Demo: approved')
                            : (ru ? 'Демо: отклонено' : 'Demo: rejected'),
                      ),
                    ),
                  ],
                ),
              )
            else if (!proposal.isDemo)
              Text(
                ru
                    ? 'Подключение авторизации ещё не реализовано.'
                    : 'Live authorization is not implemented.',
              )
            else ...[
              if (view.isResolving) const FamiliarLinearProgress(),
              if (view.hasError)
                Text(
                  ru
                      ? 'Нет проверенной квитанции. Повторите тот же выбор.'
                      : 'No verified receipt. Retry the same decision.',
                  style: TextStyle(color: scheme.error),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FamiliarOutlinedButton(
                    key: Key('proposalReject:${proposal.id}'),
                    onPressed:
                        isBusy || !view.canDecide(ProposalDecision.reject)
                        ? null
                        : () => decide(ProposalDecision.reject),
                    child: Text(ru ? 'Отклонить' : 'Reject'),
                  ),
                  FamiliarFilledButton.tonal(
                    key: Key('proposalApprove:${proposal.id}'),
                    onPressed:
                        isBusy || !view.canDecide(ProposalDecision.approve)
                        ? null
                        : () => decide(ProposalDecision.approve),
                    child: Text(ru ? 'Подтвердить' : 'Approve'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
