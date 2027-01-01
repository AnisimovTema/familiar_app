import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_editorial.dart';
import '../../../shared/presentation/familiar_controls.dart';
import '../../auth/presentation/auth_bloc.dart';
import 'appearance_cubit.dart';

/// Device appearance preference, independent of account/server settings.
class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final auth = context.read<AuthBloc>();
    final session = auth.state.session;
    final preference = context.watch<AppearanceCubit>();
    final mode = preference.state;
    String label(AppearanceMode item) => switch (item) {
      AppearanceMode.system => ru ? 'Системная' : 'System',
      AppearanceMode.light => ru ? 'Светлая' : 'Light',
      AppearanceMode.dark => ru ? 'Тёмная' : 'Dark',
    };
    // Reject a callback captured by an obsolete, locked or disposed profile.
    bool current() =>
        context.mounted &&
        identical(context.read<AuthBloc>(), auth) &&
        !auth.isClosed &&
        auth.state.stage == AuthStage.unlocked &&
        !auth.state.busy &&
        identical(auth.state.session, session) &&
        identical(context.read<AppearanceCubit>(), preference) &&
        !preference.isClosed;

    void select(AppearanceMode next) {
      if (current() && preference.select(next)) {
        HapticFeedback.selectionClick();
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FamiliarSectionHeading(ru ? 'Оформление' : 'Appearance'),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(14) > 18;
            final choices = [
              for (final item in AppearanceMode.values)
                FamiliarEditorialChoice(
                  key: Key('appearance:${item.name}'),
                  label: label(item),
                  selected: mode == item,
                  onSelected: (_) => select(item),
                ),
            ];
            return Container(
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? FamiliarEditorialTheme.darkCardSurface
                    : FamiliarEditorialTheme.lightContainerSurface,
                borderRadius: BorderRadius.circular(16),
                border: MediaQuery.highContrastOf(context)
                    ? Border.all(color: Theme.of(context).colorScheme.outline)
                    : null,
              ),
              padding: const EdgeInsets.all(4),
              child: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: choices,
                    )
                  : Row(
                      children: [
                        for (final choice in choices) Expanded(child: choice),
                      ],
                    ),
            );
          },
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ValueListenableBuilder<AppearanceStorageStatus>(
            valueListenable: preference.storageStatus,
            builder: (context, status, _) {
              final caption = switch (status) {
                AppearanceStorageStatus.sessionOnly =>
                  ru
                      ? 'До перезапуска приложения · не сохраняется'
                      : 'Until app restart · not saved',
                AppearanceStorageStatus.loading =>
                  ru ? 'Загрузка оформления…' : 'Loading appearance…',
                AppearanceStorageStatus.ready =>
                  ru
                      ? 'Настройка этого устройства · не аккаунта'
                      : 'Device preference · not account',
                AppearanceStorageStatus.saving =>
                  ru ? 'Сохранение оформления…' : 'Saving appearance…',
                AppearanceStorageStatus.readFailed =>
                  ru
                      ? 'Не удалось прочитать настройку. Используется системная.'
                      : 'Could not load preference. Using System.',
                AppearanceStorageStatus.writeFailed =>
                  ru
                      ? 'Не удалось подтвердить сохранение. Сейчас тема применена.'
                      : 'Save not confirmed. Theme applied for now.',
              };
              final retry =
                  status == AppearanceStorageStatus.readFailed ||
                  status == AppearanceStorageStatus.writeFailed;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      caption,
                      key: const Key('appearanceStorageStatus'),
                      style: FamiliarEditorialType.meta(context),
                    ),
                  ),
                  if (retry)
                    FamiliarTextButton(
                      key: const Key('appearanceStorageRetry'),
                      onPressed: () {
                        if (current()) preference.retry();
                      },
                      child: Text(ru ? 'Повторить' : 'Retry'),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
