import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/glass_feature_page.dart';
import '../../../shared/presentation/glass_panel.dart';
import '../../auth/presentation/auth_bloc.dart';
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
    RuntimeMode.assistant => runtimeText(context, 'Assistant', 'Ассистент'),
    RuntimeMode.maximum => runtimeText(context, 'Maximum', 'Максимум'),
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
      'Unavailable during the Maximum preview. No live call is connected.',
      'Недоступен в деморежиме «Максимум». Реальный звонок не подключён.',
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
        children: [
          Text(
            runtimeText(
              context,
              'Demo settings · this session only. No live model or microphone.',
              'Демо-настройки · только текущий сеанс. Нет реальной модели или микрофона.',
            ),
            key: const Key('runtimeDemoLabel'),
            style: theme.textTheme.labelMedium,
          ),
          const SizedBox(height: 8),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  runtimeText(context, 'Working mode', 'Режим работы'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  runtimeText(
                    context,
                    'Assistant for everyday interaction; Maximum for complex work.',
                    'Ассистент для повседневного общения, Максимум для сложной работы.',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final mode in RuntimeMode.values)
                      FamiliarChoiceChip(
                        key: Key('runtimeMode:${mode.name}'),
                        selected:
                            state.recovery != RuntimeRecovery.blocked &&
                            state.runtime.mode == mode,
                        label: Text(modeLabel(context, mode)),
                        onSelected: !state.canEdit
                            ? null
                            : (_) => _bloc.switchMode(mode),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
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
                    style: theme.textTheme.titleSmall,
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
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      state.recovery == RuntimeRecovery.blocked
                          ? runtimeText(
                              context,
                              'Preview load failed; recovery blocked. No active mode is confirmed.',
                              'Демо-загрузка не удалась, восстановление заблокировано. Активный режим не подтверждён.',
                            )
                          : state.recovery == RuntimeRecovery.assistantRestored
                          ? runtimeText(
                              context,
                              'Assistant restored in the preview. Unfinished work is preserved.',
                              'Ассистент восстановлен в демо. Незавершённая работа сохранена.',
                            )
                          : runtimeText(
                              context,
                              'Preview setting did not change. Try again.',
                              'Демо-настройка не изменилась. Попробуй ещё раз.',
                            ),
                      key: const Key('runtimeError'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            state.recovery == RuntimeRecovery.assistantRestored
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
                if (state.recovery == RuntimeRecovery.blocked) ...[
                  const SizedBox(height: 8),
                  FamiliarOutlinedButton(
                    key: const Key('runtimeRecoverAssistant'),
                    onPressed: state.busy ? null : _bloc.recoverAssistant,
                    child: Text(
                      runtimeText(
                        context,
                        'Retry Assistant recovery',
                        'Повторить восстановление Ассистента',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  runtimeText(context, 'Idle return', 'Возврат при простое'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  runtimeText(
                    context,
                    'Return from Maximum to Assistant after inactivity. Preview preference only; no timer is running.',
                    'Возврат из «Максимум» в «Ассистент» после простоя. Только демо-настройка, таймер не запущен.',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final delay in IdleReturnDelay.values)
                      FamiliarChoiceChip(
                        key: Key('runtimeIdle:${delay.name}'),
                        selected: state.runtime.idleReturn == delay,
                        label: Text(delayLabel(context, delay)),
                        onSelected: !state.canEdit
                            ? null
                            : (_) => _bloc.setIdleReturn(delay),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  runtimeText(context, 'Availability', 'Доступность'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                FamiliarTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const FamiliarIcon(FamiliarGlyph.micNone),
                  title: Text(runtimeText(context, 'Voice call', 'Звонок')),
                  subtitle: Text(
                    callLabel(context, state.callBlock),
                    key: const Key('runtimeCallStatus'),
                  ),
                ),
                const Divider(height: 8),
                FamiliarTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const FamiliarIcon(FamiliarGlyph.bookmarkOutline),
                  title: Text(
                    runtimeText(
                      context,
                      'Active-job checkpoint',
                      'Контрольная точка поручения',
                    ),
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
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('TinyASR', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  runtimeText(
                    context,
                    'On-device speech recognition · planned Rust/FFI integration.',
                    'Локальное распознавание речи · планируется интеграция Rust/FFI.',
                  ),
                ),
                const SizedBox(height: 8),
                FamiliarSwitchTile(
                  key: const Key('runtimeAsrOptIn'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    runtimeText(
                      context,
                      'Opt in to the preview',
                      'Включить демо-настройку',
                    ),
                  ),
                  subtitle: Text(
                    runtimeText(
                      context,
                      'No microphone access is requested.',
                      'Доступ к микрофону не запрашивается.',
                    ),
                  ),
                  value: state.localAsr.demoOptIn,
                  onChanged: !state.canEdit ? null : _bloc.setLocalAsrOptIn,
                ),
                const Divider(height: 8),
                Text(
                  runtimeText(
                    context,
                    'Model: not bundled. Native integration is not connected.',
                    'Модель не включена в приложение. Нативная интеграция не подключена.',
                  ),
                  key: const Key('runtimeAsrAvailability'),
                ),
                const SizedBox(height: 4),
                Text(
                  runtimeText(
                    context,
                    'Microphone permission: not requested. No audio collected.',
                    'Разрешение микрофона не запрашивалось. Аудио не собирается.',
                  ),
                  key: const Key('runtimeAsrPermission'),
                ),
                const SizedBox(height: 4),
                Text(
                  runtimeText(
                    context,
                    'Actual support depends on benchmark and verified model assets.',
                    'Реальная поддержка зависит от теста производительности и проверенных файлов модели.',
                  ),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
