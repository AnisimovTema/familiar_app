import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../shared/presentation/familiar_editorial.dart';
import '../../auth/presentation/auth_bloc.dart';
import 'appearance_cubit.dart';

/// A genuine process-local visual preference, not an account/server setting.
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
    void select(AppearanceMode next) {
      // Reject a callback captured by an obsolete, locked or disposed profile.
      if (!context.mounted ||
          !identical(context.read<AuthBloc>(), auth) ||
          auth.isClosed ||
          auth.state.stage != AuthStage.unlocked ||
          auth.state.busy ||
          !identical(auth.state.session, session) ||
          !identical(context.read<AppearanceCubit>(), preference) ||
          preference.isClosed ||
          preference.state == next) {
        return;
      }
      preference.select(next);
      HapticFeedback.selectionClick();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FamiliarSectionHeading(ru ? 'Оформление' : 'Appearance'),
        const SizedBox(height: 4),
        Text(
          ru
              ? 'До перезапуска приложения · не сохраняется'
              : 'Until app restart · not saved',
          style: FamiliarEditorialType.meta(context),
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 330 ||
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
            return FamiliarEditorialSurface(
              radius: 16,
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
      ],
    );
  }
}
