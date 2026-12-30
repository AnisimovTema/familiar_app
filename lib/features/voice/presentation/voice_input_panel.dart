import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/familiar_controls.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_editorial.dart';
import '../data/demo_voice_adapter.dart';
import '../domain/voice_session.dart';
import 'voice_bloc.dart';

/// Explicitly synthetic UI. No permission request, audio or chat transport.
/// Ownership is bounded by the current chat widget and auth lifecycle.
class VoiceInputPanel extends StatefulWidget {
  const VoiceInputPanel({
    required this.chatId,
    required this.active,
    super.key,
  });
  final String chatId;
  final bool active;
  @override
  State<VoiceInputPanel> createState() => _VoiceInputPanelState();
}

class _VoiceInputPanelState extends State<VoiceInputPanel>
    with WidgetsBindingObserver {
  VoiceBloc? _bloc;
  bool? _russian;
  bool _foreground = true;
  bool get _enabled => widget.active && _foreground;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final russian = Localizations.localeOf(context).languageCode == 'ru';
    if (_bloc == null || russian != _russian) _replaceBloc(russian);
  }

  void _replaceBloc(bool russian) {
    final old = _bloc;
    if (old != null) unawaited(old.close());
    _russian = russian;
    final adapter = DemoVoiceAdapter(chatId: widget.chatId, russian: russian);
    _bloc = VoiceBloc(
      chatId: widget.chatId,
      capture: adapter,
      transport: adapter,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  @override
  void didUpdateWidget(covariant VoiceInputPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chatId != widget.chatId) {
      _replaceBloc(Localizations.localeOf(context).languageCode == 'ru');
    }
    if (oldWidget.active && !widget.active) _bloc?.add(const VoiceAbort());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (!foreground) _bloc?.add(const VoiceAbort());
    if (mounted && foreground != _foreground) {
      setState(() => _foreground = foreground);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final bloc = _bloc;
    if (bloc != null) unawaited(bloc.close());
    super.dispose();
  }

  void _event(VoiceEvent event) {
    final bloc = _bloc;
    if (bloc == null || bloc.isClosed) return;
    if (!_enabled) {
      bloc.add(const VoiceAbort());
      return;
    }
    if (event is VoicePressed || event is VoiceStartLocked) {
      FocusScope.of(context).unfocus();
    }
    bloc.add(event);
  }

  @override
  Widget build(BuildContext context) {
    final bloc = _bloc!;
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final theme = Theme.of(context);
    return BlocConsumer<VoiceBloc, VoiceState>(
      bloc: bloc,
      listenWhen: (previous, current) => previous.phase != current.phase,
      listener: (_, state) {
        if (!_enabled) return;
        if (state.phase == VoicePhase.locked) {
          HapticFeedback.mediumImpact();
        } else if (state.phase == VoicePhase.listening ||
            state.phase == VoicePhase.transcribing ||
            state.phase == VoicePhase.interrupted ||
            state.phase == VoicePhase.idle) {
          HapticFeedback.selectionClick();
        }
      },
      builder: (context, state) {
        final status = switch (state.phase) {
          VoicePhase.idle => ru ? 'Голосовая демоверсия' : 'Voice demo',
          VoicePhase.listening =>
            ru ? 'Удержание · демо' : 'Listening state · demo',
          VoicePhase.locked =>
            ru ? 'Зафиксировано · демо' : 'Locked capture · demo',
          VoicePhase.transcribing =>
            ru ? 'Расшифровка · демо' : 'Transcribing · demo',
          VoicePhase.assistantSpeaking =>
            ru ? 'Ответ · без звука (демо)' : 'Speaking state · silent demo',
          VoicePhase.interrupted =>
            ru ? 'Ответ прерван · демо' : 'Interrupted · demo',
          VoicePhase.error =>
            ru ? 'Голос недоступен · демо' : 'Voice unavailable · demo',
        };
        final detail = state.hasActiveCapture && state.partial.isNotEmpty
            ? state.partial
            : state.reply.isNotEmpty
            ? state.reply
            : state.transcript;
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
          child: FamiliarEditorialSurface(
            radius: 18,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Semantics(
                      button: true,
                      enabled: _enabled && state.canStart,
                      label: ru
                          ? 'Начать голосовую демоверсию без микрофона'
                          : 'Start voice demo without microphone',
                      hint: ru
                          ? 'Для записи без удержания используйте фиксацию'
                          : 'Use hands-free mode without holding',
                      onTap: _enabled && state.canStart
                          ? () => _event(const VoiceStartLocked())
                          : null,
                      excludeSemantics: true,
                      child: Listener(
                        key: const Key('voiceMic'),
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (event) {
                          if (event.buttons != kPrimaryButton) return;
                          _event(
                            VoicePressed(
                              event.pointer,
                              event.position.dx,
                              event.position.dy,
                              event.timeStamp,
                            ),
                          );
                        },
                        onPointerMove: (event) {
                          if (event.buttons != kPrimaryButton) {
                            _event(VoicePointerLost(event.pointer));
                            return;
                          }
                          _event(
                            VoiceMoved(
                              event.pointer,
                              event.position.dx,
                              event.position.dy,
                            ),
                          );
                        },
                        onPointerUp: (event) => _event(
                          VoiceReleased(
                            event.pointer,
                            event.timeStamp,
                            event.position.dx,
                            event.position.dy,
                          ),
                        ),
                        onPointerCancel: (event) =>
                            _event(VoicePointerLost(event.pointer)),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: state.hasActiveCapture
                                ? theme.colorScheme.primary
                                : theme.colorScheme.primaryContainer,
                          ),
                          child: FamiliarIcon(
                            state.phase == VoicePhase.locked
                                ? FamiliarGlyph.lockOutline
                                : FamiliarGlyph.micNone,
                            color: state.hasActiveCapture
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              status,
                              key: const Key('voiceStatus'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: FamiliarEditorialType.item(context),
                            ),
                          ),
                          Text(
                            ru
                                ? 'Микрофон не используется'
                                : 'No microphone used',
                            key: const Key('voiceDemoDisclosure'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: FamiliarEditorialType.meta(context),
                          ),
                        ],
                      ),
                    ),
                    if (state.canStart)
                      FamiliarIconButton(
                        key: const Key('voiceHandsFree'),
                        tooltip: ru ? 'Начать с фиксацией' : 'Start hands-free',
                        onPressed: _enabled
                            ? () => _event(const VoiceStartLocked())
                            : null,
                        icon: const FamiliarIcon(FamiliarGlyph.lockOpen),
                      ),
                    if (state.phase == VoicePhase.locked)
                      FamiliarIconButton(
                        key: const Key('voiceStopSend'),
                        tooltip: ru
                            ? 'Остановить и отправить демо'
                            : 'Stop and send demo',
                        onPressed: _enabled
                            ? () => _event(const VoiceStopAndSend())
                            : null,
                        icon: const FamiliarIcon(FamiliarGlyph.arrowUpward),
                      ),
                    if (state.hasActiveCapture ||
                        state.phase == VoicePhase.transcribing)
                      FamiliarIconButton(
                        key: const Key('voiceCancel'),
                        tooltip: ru ? 'Отменить демо' : 'Cancel demo',
                        onPressed: _enabled
                            ? () => _event(const VoiceAbort())
                            : null,
                        icon: const FamiliarIcon(FamiliarGlyph.close),
                      ),
                    if (state.phase == VoicePhase.assistantSpeaking)
                      FamiliarIconButton(
                        key: const Key('voiceInterrupt'),
                        tooltip: ru
                            ? 'Прервать демо-ответ'
                            : 'Interrupt demo reply',
                        onPressed: _enabled
                            ? () => _event(const VoiceInterrupt())
                            : null,
                        icon: const FamiliarIcon(
                          FamiliarGlyph.stopCircleOutlined,
                        ),
                      ),
                  ],
                ),
                if (state.phase == VoicePhase.listening)
                  Text(
                    ru
                        ? 'Свайп вверх — фиксация · в сторону — отмена'
                        : 'Swipe up to lock · sideways to cancel',
                    key: const Key('voiceGestureHint'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                if (state.phase == VoicePhase.transcribing)
                  const FamiliarLinearProgress(),
                if (detail.isNotEmpty)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      detail,
                      key: const Key('voiceFixtureText'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                if (state.phase == VoicePhase.error)
                  Text(
                    state.failure == VoiceFailureKind.unavailable
                        ? (ru
                              ? 'Нет доступного голосового модуля'
                              : 'Voice module unavailable')
                        : (ru
                              ? 'Демо не завершено. Начните заново.'
                              : 'Demo did not complete. Start again.'),
                    key: const Key('voiceError'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
