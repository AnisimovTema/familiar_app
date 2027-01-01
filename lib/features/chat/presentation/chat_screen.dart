import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_editorial.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/chat_repository.dart';
import '../domain/outgoing_receipt.dart';
import 'outgoing_receipt_mark.dart';
import 'chat_bloc.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    this.title,
    this.projectTitle,
    this.onOpenConversations,
    this.voicePanel,
    this.onReviewExactPlan,
    this.canInteractWithDemoReactions,
    super.key,
  });
  final String? title, projectTitle;
  final Widget? voicePanel;
  final VoidCallback? onOpenConversations;
  final VoidCallback? onReviewExactPlan;
  final bool Function()? canInteractWithDemoReactions;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _inputFocus = FocusNode();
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
    _inputFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty || context.read<ChatBloc>().state.isBusy) return;
    context.read<ChatBloc>().add(ChatSubmitted(text));
    _controller.clear();
  }

  void _prepareDraft(String text) {
    // A suggested beginning is editing only, never submission or approval.
    // Do not replace even whitespace in a draft.
    if (_controller.text.isNotEmpty || context.read<ChatBloc>().state.isBusy) {
      return;
    }
    HapticFeedback.selectionClick();
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _inputFocus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_inputFocus.hasFocus || _inputFocus.context == null) {
        return;
      }
      Scrollable.ensureVisible(_inputFocus.context!, alignment: 1);
    });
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
              final empty = state.messages.isEmpty && !state.isBusy;
              final messages = empty
                  ? _ChatWelcome(
                      controller: _controller,
                      onPrepareDraft: _prepareDraft,
                      compact: scrollChrome,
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
                        final messageContent = Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: isUser
                              ? ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 520,
                                  ),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: FamiliarEditorialTheme.of(context)
                                          .selection,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      child: _MessageContent(
                                        message: message,
                                        outgoing: state.outgoing[message.id],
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
                        );
                        return Column(
                          crossAxisAlignment: isUser
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            if (state.demoReactions[message.id]
                                case final reactions?)
                              _DemoReactionControls(
                                key: ValueKey('demoReaction:${message.id}'),
                                message: message,
                                reactions: reactions,
                                child: messageContent,
                                canInteract: () =>
                                    mounted &&
                                    (widget.canInteractWithDemoReactions
                                            ?.call() ??
                                        false),
                              )
                            else
                              messageContent,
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
                  _ChatToolbar(
                    title:
                        widget.title ?? (ru ? 'Личный чат' : 'Personal chat'),
                    projectTitle: widget.projectTitle,
                    onOpenConversations: widget.onOpenConversations,
                    demoToolsOpen: _demoToolsOpen,
                    onToggleDemoTools: () {
                      HapticFeedback.selectionClick();
                      setState(() => _demoToolsOpen = !_demoToolsOpen);
                    },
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
                            if (state.demoReactions.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Text(
                                  ru
                                      ? 'Удерживайте сообщение для демо-реакций'
                                      : 'Long press a message for demo reactions',
                                  style: FamiliarEditorialType.meta(context),
                                ),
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
                  if (scrollChrome && empty)
                    messages
                  else if (scrollChrome)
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
                    focusNode: _inputFocus,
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

/// A quiet navigation layer above the conversation, distinct from message
/// content. Both controls keep full-size hit areas; the actual chat and project
/// names remain readable and can wrap rather than being replaced by app branding.
class _ChatToolbar extends StatelessWidget {
  const _ChatToolbar({
    required this.title,
    required this.projectTitle,
    required this.onOpenConversations,
    required this.demoToolsOpen,
    required this.onToggleDemoTools,
  });

  final String title;
  final String? projectTitle;
  final VoidCallback? onOpenConversations;
  final bool demoToolsOpen;
  final VoidCallback onToggleDemoTools;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        key: const Key('chatToolbar'),
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (onOpenConversations != null)
            _ChatToolbarControl(
              key: const Key('workspaceOpen'),
              label: ru ? 'Открыть список чатов' : 'Open conversations',
              glyph: FamiliarGlyph.list,
              onPressed: onOpenConversations!,
            )
          else
            const SizedBox(width: 48),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    key: const Key('chatToolbarTitle'),
                    textAlign: TextAlign.center,
                    style: FamiliarEditorialType.section(context),
                  ),
                ),
                if (projectTitle != null)
                  Text(
                    projectTitle!,
                    key: const Key('chatToolbarProject'),
                    textAlign: TextAlign.center,
                    style: FamiliarEditorialType.secondary(context),
                  ),
                const SizedBox(height: 2),
                Text(
                  ru
                      ? 'Демо — без подключения к ядру'
                      : 'Demo — not connected to Core',
                  textAlign: TextAlign.center,
                  style: FamiliarEditorialType.meta(context),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _ChatToolbarControl(
            key: const Key('chatDemoTools'),
            label: ru ? 'Демо-инструменты' : 'Demo tools',
            glyph: FamiliarGlyph.tune,
            selected: demoToolsOpen,
            expanded: demoToolsOpen,
            onPressed: onToggleDemoTools,
          ),
        ],
      ),
    );
  }
}

/// Existing custom press/focus/tooltip behavior, existing SVG catalog and
/// porcelain surface. No new icon asset or simulated native Liquid Glass.
class _ChatToolbarControl extends StatelessWidget {
  const _ChatToolbarControl({
    required this.label,
    required this.glyph,
    required this.onPressed,
    this.selected = false,
    this.expanded,
    super.key,
  });

  final String label;
  final FamiliarGlyph glyph;
  final VoidCallback onPressed;
  final bool selected;
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final palette = FamiliarEditorialTheme.of(context);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: label,
      button: true,
      enabled: true,
      expanded: expanded,
      onTap: onPressed,
      child: FamiliarPressable(
        tooltip: label,
        onPressed: onPressed,
        radius: 24,
        padding: const EdgeInsets.all(10),
        fill: selected ? palette.selection : palette.surface,
        edge: MediaQuery.highContrastOf(context)
            ? Theme.of(context).colorScheme.outline
            : palette.divider,
        foreground: palette.accent,
        child: FamiliarIcon(glyph, color: palette.accent, size: 22),
      ),
    );
  }
}

/// Empty conversation offers two editable beginnings, not service promises.
/// With large text or a short viewport the inherited outer scroll owns the
/// whole chrome; no nested fixed-height welcome panel hides its controls.
class _ChatWelcome extends StatelessWidget {
  const _ChatWelcome({
    required this.controller,
    required this.onPrepareDraft,
    required this.compact,
  });
  final TextEditingController controller;
  final ValueChanged<String> onPrepareDraft;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final palette = FamiliarEditorialTheme.of(context);
    final content = Padding(
      padding: EdgeInsets.fromLTRB(24, compact ? 8 : 20, 24, compact ? 8 : 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!compact) ...[
                Container(
                  height: 48,
                  width: 48,
                  decoration: BoxDecoration(
                    color: palette.selection,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Center(
                    child: FamiliarIcon(
                      FamiliarGlyph.autoAwesome,
                      size: 26,
                      color: palette.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Text(
                ru ? 'С чего начнём?' : 'Where shall we start?',
                key: const Key('chatEmptyHint'),
                style: compact
                    ? FamiliarEditorialType.detail(context)
                    : FamiliarEditorialType.page(context),
              ),
              if (!compact) ...[
                const SizedBox(height: 6),
                Text(
                  ru
                      ? 'Любая мысль, вопрос или маленький план.'
                      : 'A thought, a question, or a small plan.',
                  style: FamiliarEditorialType.secondary(context),
                ),
              ],
              if (value.text.isEmpty) ...[
                SizedBox(height: compact ? 8 : 18),
                Text(
                  ru ? 'Начало сообщения' : 'Start a draft',
                  style: FamiliarEditorialType.meta(context),
                ),
                const SizedBox(height: 4),
                _DraftBeginning(
                  key: const Key('chatDraftPlan'),
                  label: ru ? 'Составить план на сегодня' : 'Plan today',
                  onTap: () => onPrepareDraft(
                    ru
                        ? 'Помоги составить план на сегодня.'
                        : 'Help me plan today.',
                  ),
                ),
                const FamiliarEditorialDivider(),
                _DraftBeginning(
                  key: const Key('chatDraftQuestion'),
                  label: ru
                      ? 'Разобраться с вопросом'
                      : 'Think through a question',
                  onTap: () => onPrepareDraft(
                    ru ? 'Помоги разобраться: ' : 'Help me think through: ',
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  ru
                      ? 'Подставим текст, отправишь сам.'
                      : 'Fills the field. You send it.',
                  style: FamiliarEditorialType.meta(context),
                ),
              ] else ...[
                const SizedBox(height: 12),
                Text(
                  ru
                      ? 'Допиши мысль и отправь, когда будешь готов.'
                      : 'Finish your thought, then send when ready.',
                  style: FamiliarEditorialType.secondary(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return compact
        ? Align(alignment: Alignment.centerLeft, child: content)
        : Align(
            alignment: Alignment.bottomLeft,
            child: SingleChildScrollView(child: content),
          );
  }
}

class _DraftBeginning extends StatelessWidget {
  const _DraftBeginning({required this.label, required this.onTap, super.key});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FamiliarPressable(
    onPressed: onTap,
    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: FamiliarEditorialType.item(context)),
        ),
        const SizedBox(width: 8),
        FamiliarIcon(
          FamiliarGlyph.chevronRight,
          size: 18,
          color: FamiliarEditorialTheme.of(context).accent,
        ),
      ],
    ),
  );
}

/// Keep input and implemented voice controls in one surface. The voice widget
/// retains its identity through text edits, IME resizing and voice phases.
class _ChatComposer extends StatefulWidget {
  const _ChatComposer({
    required this.controller,
    required this.focusNode,
    required this.isBusy,
    required this.onSend,
    this.voicePanel,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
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
                  focusNode: widget.focusNode,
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

// Keep platform emoji preferred over the application's editorial text font.
const _reactionFontFallback = [
  'Apple Color Emoji',
  'Noto Color Emoji',
  'Segoe UI Emoji',
];

String _reactionGlyph(DemoReactionEmoji emoji) => switch (emoji) {
  DemoReactionEmoji.like => '👍',
  DemoReactionEmoji.heart => '❤️',
  DemoReactionEmoji.laugh => '😂',
  DemoReactionEmoji.surprised => '😮',
  DemoReactionEmoji.sad => '😢',
  DemoReactionEmoji.dislike => '👎',
};

String _reactionName(DemoReactionEmoji emoji, bool ru) => switch (emoji) {
  DemoReactionEmoji.like => ru ? 'Нравится' : 'Like',
  DemoReactionEmoji.heart => ru ? 'Сердце' : 'Heart',
  DemoReactionEmoji.laugh => ru ? 'Смешно' : 'Laugh',
  DemoReactionEmoji.surprised => ru ? 'Удивление' : 'Surprised',
  DemoReactionEmoji.sad => ru ? 'Грустно' : 'Sad',
  DemoReactionEmoji.dislike => ru ? 'Не нравится' : 'Dislike',
};

/// The two strips are explicitly separate local demo authors. No assistant
/// reaction is automatically generated and no remote action is sent.
class _DemoReactionControls extends StatefulWidget {
  const _DemoReactionControls({
    required this.message,
    required this.reactions,
    required this.canInteract,
    required this.child,
    super.key,
  });
  final ChatMessage message;
  final DemoMessageReactions reactions;
  final bool Function() canInteract;
  final Widget child;
  @override
  State<_DemoReactionControls> createState() => _DemoReactionControlsState();
}

class _DemoReactionControlsState extends State<_DemoReactionControls> {
  bool _expanded = false;
  int _interactionEpoch = 0;
  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final bloc = context.read<ChatBloc>();
    final message = widget.message;
    final reactions = widget.reactions;
    final epoch = ++_interactionEpoch;
    bool current() =>
        mounted &&
        epoch == _interactionEpoch &&
        widget.canInteract() &&
        identical(context.read<ChatBloc>(), bloc) &&
        !bloc.isClosed &&
        identical(widget.message, message) &&
        identical(widget.reactions, reactions) &&
        identical(bloc.state.demoReactions[message.id], reactions);
    void choose(DemoReactionAuthor author, DemoReactionEmoji? emoji) {
      if (!_expanded || !current()) return;
      HapticFeedback.selectionClick();
      bloc.add(
        ChatDemoReactionSelected(
          chatId: bloc.chatId,
          message: message,
          expectedRevision: reactions.revision,
          author: author,
          emoji: emoji,
        ),
      );
    }

    void toggle() {
      if (!current()) return;
      setState(() {
        _interactionEpoch++;
        _expanded = !_expanded;
      });
    }

    final you = ru ? 'Вы' : 'You';
    final assistant = ru ? 'Демо Ассистессы' : 'Demo assistant';
    return Column(
      crossAxisAlignment: message.role == MessageRole.user
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FocusableActionDetector(
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                toggle();
                return null;
              },
            ),
          },
          child: Semantics(
            key: Key('reactionOpen:${message.id}'),
            container: true,
            onLongPress: toggle,
            hint: ru
                ? 'Удерживайте для демо-реакций'
                : 'Long press for demo reactions',
            child: GestureDetector(
              excludeFromSemantics: true,
              onLongPress: toggle,
              child: widget.child,
            ),
          ),
        ),
        if (_expanded ||
            reactions.owner != null ||
            reactions.assistantFixture != null)
          FamiliarPressable(
            key: Key('reactionSummary:${message.id}'),
            selected: _expanded,
            onPressed: toggle,
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  ru ? 'Реакции · демо' : 'Reactions · demo',
                  style: FamiliarEditorialType.meta(context),
                ),
                if (reactions.owner case final emoji?)
                  Text(
                    '$you ${_reactionGlyph(emoji)}',
                    style: const TextStyle(
                      fontFamilyFallback: _reactionFontFallback,
                    ),
                  ),
                if (reactions.assistantFixture case final emoji?)
                  Text(
                    '$assistant ${_reactionGlyph(emoji)}',
                    style: const TextStyle(
                      fontFamilyFallback: _reactionFontFallback,
                    ),
                  ),
              ],
            ),
          ),
        if (_expanded) ...[
          Text(
            ru
                ? 'Только в этой демо-сессии, без синхронизации.'
                : 'This demo session only, no sync.',
            style: FamiliarEditorialType.meta(context),
          ),
          for (final (author, label, selected) in [
            (DemoReactionAuthor.owner, you, reactions.owner),
            (
              DemoReactionAuthor.assistantFixture,
              ru ? 'Пример реакции Ассистессы' : 'Sample assistant reaction',
              reactions.assistantFixture,
            ),
          ]) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                label,
                style: FamiliarEditorialType.secondary(context),
              ),
            ),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final emoji in DemoReactionEmoji.values)
                  FamiliarPressable(
                    key: Key(
                      'reaction:${message.id}:${author.name}:${emoji.name}',
                    ),
                    selected: selected == emoji,
                    tooltip: '$label: ${_reactionName(emoji, ru)}',
                    fill: selected == emoji
                        ? FamiliarEditorialTheme.of(context).selection
                        : Colors.transparent,
                    radius: 16,
                    padding: const EdgeInsets.all(8),
                    onPressed: () =>
                        choose(author, selected == emoji ? null : emoji),
                    child: Text(
                      _reactionGlyph(emoji),
                      style: const TextStyle(
                        fontSize: 20,
                        fontFamilyFallback: _reactionFontFallback,
                      ),
                    ),
                  ),
                if (selected != null)
                  FamiliarTextButton(
                    key: Key('reactionRemove:${message.id}:${author.name}'),
                    onPressed: () => choose(author, null),
                    child: Text(ru ? 'Убрать' : 'Remove'),
                  ),
              ],
            ),
          ],
        ],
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
