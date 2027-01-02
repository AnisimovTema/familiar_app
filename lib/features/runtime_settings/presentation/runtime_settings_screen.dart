import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/familiar_editorial.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../../incoming_call/presentation/incoming_notification_status_panel.dart';
import '../domain/runtime_settings.dart';
import 'runtime_settings_bloc.dart';

String runtimeText(BuildContext context, String en, String ru) =>
    Localizations.localeOf(context).languageCode == 'ru' ? ru : en;

String runtimeHeading(BuildContext context) =>
    runtimeText(context, 'Runtime and voice', 'Режим работы и голос');

void openRuntimeSettings(BuildContext context) {
  final bloc = context.read<RuntimeSettingsBloc?>();
  final auth = context.read<AuthBloc>();
  if (bloc == null ||
      auth.state.stage != AuthStage.unlocked ||
      auth.state.session?.isDemo != true) {
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: bloc),
          BlocProvider.value(value: auth),
        ],
        child: BlocBuilder<AuthBloc, AuthState>(
          builder: (_, state) =>
              state.stage == AuthStage.unlocked && state.session?.isDemo == true
              ? const RuntimeSettingsScreen()
              : const SizedBox.shrink(),
        ),
      ),
    ),
  );
}

class RuntimeSettingsScreen extends StatefulWidget {
  const RuntimeSettingsScreen({super.key});

  @override
  State<RuntimeSettingsScreen> createState() => _RuntimeSettingsScreenState();
}

class _RuntimeSettingsScreenState extends State<RuntimeSettingsScreen>
    with WidgetsBindingObserver {
  late final RuntimeSettingsBloc _bloc;
  final _modeStatusAnchor = GlobalKey();

  @override
  void initState() {
    super.initState();
    _bloc = context.read<RuntimeSettingsBloc>();
    WidgetsBinding.instance.addObserver(this);
    _bloc.openView();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final auth = context.read<AuthBloc?>();
      if (auth == null || auth.state.stage == AuthStage.unlocked) {
        _bloc.openView();
      }
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _bloc.closeView();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bloc.closeView();
    super.dispose();
  }

  String modeLabel(BuildContext context, RuntimeMode mode) => switch (mode) {
    RuntimeMode.assistant => 'Maid',
    RuntimeMode.maximum => 'Agent',
  };

  String delayLabel(BuildContext context, IdleReturnDelay delay) =>
      delay.duration == null
      ? runtimeText(context, 'Off', 'Выкл.')
      : '${delay.duration!.inMinutes} ${runtimeText(context, 'min', 'мин')}';

  String callLabel(
    BuildContext context,
    RuntimeCallBlock reason,
  ) => switch (reason) {
    RuntimeCallBlock.disconnected => runtimeText(
      context,
      'Unavailable: Core and audio are not connected in the demo.',
      'Недоступен: ядро и звук не подключены в демоверсии.',
    ),
    RuntimeCallBlock.switchingModel => runtimeText(
      context,
      'Temporarily unavailable: preview model switch. No live call.',
      'Временно недоступен: демо-переключение модели. Реального звонка нет.',
    ),
    RuntimeCallBlock.maximumPreview => runtimeText(
      context,
      'Unavailable during the Agent preview. No live call is connected.',
      'Недоступен в деморежиме Agent. Реальный звонок не подключён.',
    ),
    RuntimeCallBlock.recoveryBlocked => runtimeText(
      context,
      'Unavailable: preview recovery is blocked. Active mode is not confirmed.',
      'Недоступен: демо-восстановление заблокировано. Активный режим не подтверждён.',
    ),
  };

  String checkpointLabel(BuildContext context, RuntimeCheckpoint checkpoint) =>
      switch (checkpoint) {
        RuntimeCheckpoint.none => runtimeText(
          context,
          'No checkpoint in this fixture.',
          'В этом примере нет контрольной точки.',
        ),
        RuntimeCheckpoint.demoActiveJob => runtimeText(
          context,
          'Example active job: no checkpoint yet.',
          'Пример активного поручения: контрольной точки пока нет.',
        ),
        RuntimeCheckpoint.demoSaved => runtimeText(
          context,
          'Example checkpoint saved in the preview only.',
          'Пример контрольной точки сохранён только в демо.',
        ),
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocConsumer<RuntimeSettingsBloc, RuntimeSettingsState>(
      listenWhen: (previous, current) =>
          previous.recovery == RuntimeRecovery.blocked &&
          current.recovery == RuntimeRecovery.assistantRestored,
      listener: (context, _) {
        // The retry button disappears on success; keep the explicit result
        // visible rather than leaving the owner scrolled past it.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final anchor = _modeStatusAnchor.currentContext;
          if (!mounted || anchor == null) return;
          Scrollable.ensureVisible(
            anchor,
            alignment: 0.1,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 150),
          );
        });
      },
      builder: (context, state) => GlassFeaturePage(
        title: runtimeHeading(context),
        maxContentWidth: 640,
        editorialHeader: true,
        children: [
          Text(
            runtimeText(
              context,
              'Preview · this session only. No live model or microphone.',
              'Демо · только этот сеанс. Модель и микрофон не подключены.',
            ),
            key: const Key('runtimeDemoLabel'),
            style: FamiliarEditorialType.secondary(context),
          ),
          const SizedBox(height: 16),
          FamiliarSectionHeading(
            runtimeText(context, 'Working mode', 'Режим работы'),
          ),
          const SizedBox(height: 8),
          FamiliarEditorialSurface(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _RuntimeChoiceGrid(
                  modes: true,
                  children: [
                    for (final mode in RuntimeMode.values)
                      FamiliarEditorialChoice(
                        key: Key('runtimeMode:${mode.name}'),
                        selected:
                            state.recovery != RuntimeRecovery.blocked &&
                            state.runtime.mode == mode,
                        label: modeLabel(context, mode),
                        subtitle: mode == RuntimeMode.assistant
                            ? runtimeText(
                                context,
                                'Everyday interaction',
                                'Повседневное общение',
                              )
                            : runtimeText(
                                context,
                                'Complex work',
                                'Сложная работа',
                              ),
                        onSelected: !state.canEdit
                            ? null
                            : (_) => _bloc.switchMode(mode),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        key: _modeStatusAnchor,
                        liveRegion: true,
                        child: Text(
                          state.targetMode != null
                              ? '${runtimeText(context, 'Loading preview mode', 'Загрузка деморежима')}: ${modeLabel(context, state.targetMode!)}'
                              : state.recovery == RuntimeRecovery.blocked
                              ? '${runtimeText(context, 'Last confirmed preview', 'Последний подтверждённый деморежим')}: ${modeLabel(context, state.runtime.mode)}'
                              : '${runtimeText(context, 'Selected preview', 'Выбранный деморежим')}: ${modeLabel(context, state.runtime.mode)}',
                          key: const Key('runtimeModeStatus'),
                          style: FamiliarEditorialType.secondary(context),
                        ),
                      ),
                      if (state.busy) ...[
                        const SizedBox(height: 8),
                        FamiliarLinearProgress(
                          key: const Key('runtimePending'),
                          semanticsLabel: runtimeText(
                            context,
                            'Demo setting pending',
                            'Демо-настройка выполняется',
                          ),
                        ),
                      ],
                      if (state.recovery != RuntimeRecovery.none ||
                          state.failure != null) ...[
                        const SizedBox(height: 12),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            state.recovery == RuntimeRecovery.blocked
                                ? runtimeText(
                                    context,
                                    'Preview load failed; recovery blocked. No active mode is confirmed.',
                                    'Демо-загрузка не удалась, восстановление заблокировано. Активный режим не подтверждён.',
                                  )
                                : state.recovery ==
                                      RuntimeRecovery.assistantRestored
                                ? runtimeText(
                                    context,
                                    'Maid restored in the preview. Unfinished work is preserved.',
                                    'Maid восстановлен в демо. Незавершённая работа сохранена.',
                                  )
                                : runtimeText(
                                    context,
                                    'Preview setting did not change. Try again.',
                                    'Демо-настройка не изменилась. Попробуй ещё раз.',
                                  ),
                            key: const Key('runtimeError'),
                            style: FamiliarEditorialType.secondary(context)
                                .copyWith(
                                  color:
                                      state.recovery ==
                                          RuntimeRecovery.assistantRestored
                                      ? FamiliarEditorialTheme.of(context)
                                            .primary
                                      : theme.colorScheme.error,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ),
                      ],
                      if (state.recovery == RuntimeRecovery.blocked) ...[
                        const SizedBox(height: 12),
                        FamiliarFilledButton(
                          key: const Key('runtimeRecoverAssistant'),
                          onPressed: state.busy ? null : _bloc.recoverAssistant,
                          child: Text(
                            runtimeText(
                              context,
                              'Retry Maid recovery',
                              'Повторить восстановление Maid',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FamiliarSectionHeading(
            runtimeText(context, 'Idle return', 'Возврат при простое'),
          ),
          const SizedBox(height: 4),
          Text(
            runtimeText(
              context,
              'Return to Maid after Agent is idle. No timer is running.',
              'Возврат в Maid после простоя Agent. Таймер не запущен.',
            ),
            style: FamiliarEditorialType.secondary(context),
          ),
          const SizedBox(height: 8),
          FamiliarEditorialSurface(
            radius: 16,
            padding: const EdgeInsets.all(5),
            child: _RuntimeChoiceGrid(
              children: [
                for (final delay in IdleReturnDelay.values)
                  FamiliarEditorialChoice(
                    key: Key('runtimeIdle:${delay.name}'),
                    selected: state.runtime.idleReturn == delay,
                    label: delayLabel(context, delay),
                    onSelected: !state.canEdit
                        ? null
                        : (_) => _bloc.setIdleReturn(delay),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FamiliarSectionHeading(
            runtimeText(context, 'Availability', 'Доступность'),
          ),
          const SizedBox(height: 4),
          FamiliarTile(
            contentPadding: EdgeInsets.zero,
            leading: const FamiliarIcon(FamiliarGlyph.micNone),
            title: Text(
              runtimeText(context, 'Voice call', 'Звонок'),
              style: FamiliarEditorialType.item(context),
            ),
            subtitle: Text(
              callLabel(context, state.callBlock),
              key: const Key('runtimeCallStatus'),
              style: FamiliarEditorialType.secondary(context),
            ),
          ),
          const FamiliarEditorialDivider(),
          const IncomingNotificationDemoSettings(),
          const FamiliarEditorialDivider(),
          FamiliarTile(
            contentPadding: EdgeInsets.zero,
            leading: const FamiliarIcon(FamiliarGlyph.bookmarkOutline),
            title: Text(
              runtimeText(
                context,
                'Active-job checkpoint',
                'Контрольная точка поручения',
              ),
              style: FamiliarEditorialType.item(context),
            ),
            subtitle: Text(
              state.pending == RuntimeSettingsOperation.switchMode &&
                      state.runtime.checkpoint != RuntimeCheckpoint.none
                  ? runtimeText(
                      context,
                      'Preview checkpoint while switching. No real job is running.',
                      'Демо-точка при переключении. Реальное поручение не выполняется.',
                    )
                  : checkpointLabel(context, state.runtime.checkpoint),
              key: const Key('runtimeCheckpointStatus'),
              style: FamiliarEditorialType.secondary(context),
            ),
          ),
          const SizedBox(height: 24),
          const FamiliarSectionHeading('TinyASR'),
          const SizedBox(height: 4),
          Text(
            runtimeText(
              context,
              'On-device speech recognition · planned Rust/FFI integration.',
              'Локальное распознавание речи · планируется интеграция Rust/FFI.',
            ),
            style: FamiliarEditorialType.secondary(context),
          ),
          const SizedBox(height: 4),
          FamiliarSwitchTile(
            key: const Key('runtimeAsrOptIn'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              runtimeText(
                context,
                'Opt in to the preview',
                'Включить демо-настройку',
              ),
              style: FamiliarEditorialType.item(context),
            ),
            value: state.localAsr.demoOptIn,
            onChanged: !state.canEdit ? null : _bloc.setLocalAsrOptIn,
          ),
          const FamiliarEditorialDivider(),
          Text(
            runtimeText(
              context,
              'Model: not bundled. Native integration is not connected.',
              'Модель не включена в приложение. Нативная интеграция не подключена.',
            ),
            key: const Key('runtimeAsrAvailability'),
            style: FamiliarEditorialType.secondary(context),
          ),
          const SizedBox(height: 6),
          Text(
            runtimeText(
              context,
              'Microphone permission: not requested. No audio collected.',
              'Разрешение микрофона не запрашивалось. Аудио не собирается.',
            ),
            key: const Key('runtimeAsrPermission'),
            style: FamiliarEditorialType.secondary(context),
          ),
          const SizedBox(height: 6),
          Text(
            runtimeText(
              context,
              'Actual support depends on benchmark and verified model assets.',
              'Реальная поддержка зависит от теста производительности и проверенных файлов модели.',
            ),
            style: FamiliarEditorialType.meta(context),
          ),
        ],
      ),
    );
  }
}

/// Equal-width related choices; when text grows there is a purposeful second
/// row rather than an orphaned narrow chip. No state or business logic here.
class _RuntimeChoiceGrid extends StatelessWidget {
  const _RuntimeChoiceGrid({required this.children, this.modes = false});
  final List<Widget> children;
  final bool modes;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14);
      final columns = modes
          ? constraints.maxWidth >= 300 && scale <= 18
                ? 2
                : 1
          : constraints.maxWidth >= 560 && scale <= 18
          ? 5
          : constraints.maxWidth >= 310 && scale <= 18
          ? 3
          : 2;
      return Column(
        children: [
          for (var start = 0; start < children.length; start += columns) ...[
            if (start > 0) const SizedBox(height: 4),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (
                    var i = start;
                    i < (start + columns).clamp(0, children.length);
                    i++
                  ) ...[
                    if (i > start) const SizedBox(width: 4),
                    Expanded(child: children[i]),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}
