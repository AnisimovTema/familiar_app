import 'package:familiar/shared/presentation/familiar_icon.dart';

import '../../../shared/presentation/familiar_controls.dart';
import '../../../shared/presentation/familiar_editorial.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'auth_bloc.dart';
import 'auth_screens.dart';

class AuthSecurityPanel extends StatelessWidget {
  const AuthSecurityPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, state) {
        final bloc = context.read<AuthBloc>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FamiliarTile(
              contentPadding: EdgeInsets.zero,
              leading: const FamiliarIcon(FamiliarGlyph.lockOutline),
              title: Text(ru ? 'Защита приложения' : 'App protection'),
              subtitle: Text(
                state.configuration.hasPin
                    ? (ru ? 'PIN установлен' : 'PIN configured')
                    : (ru ? 'PIN не установлен' : 'No PIN configured'),
              ),
            ),
            const FamiliarEditorialDivider(),
            if (state.configuration.hasPin)
              FamiliarTile(
                key: const Key('authLockNow'),
                contentPadding: EdgeInsets.zero,
                title: Text(ru ? 'Заблокировать' : 'Lock now'),
                enabled: !state.busy,
                onTap: state.busy
                    ? null
                    : () => bloc.add(const AuthLockRequested()),
              )
            else
              FamiliarTile(
                key: const Key('authSetPin'),
                contentPadding: EdgeInsets.zero,
                title: Text(ru ? 'Создать демо PIN' : 'Set demo PIN'),
                enabled: !state.busy,
                onTap: state.busy
                    ? null
                    : () => bloc.add(const AuthSetPinRequested()),
              ),
            const FamiliarEditorialDivider(),
            if (state.canUseDemoBiometrics)
              FamiliarSwitchTile(
                key: const Key('authBiometricEnable'),
                contentPadding: EdgeInsets.zero,
                title: Text(ru ? 'Демо-биометрия' : 'Demo biometrics'),
                subtitle: Text(
                  ru ? 'Синтетическая проверка' : 'Synthetic verification',
                ),
                value: state.configuration.biometricEnabled,
                onChanged: state.busy
                    ? null
                    : (enabled) => bloc.add(AuthBiometricsChanged(enabled)),
              )
            else
              FamiliarTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  ru ? 'Биометрия недоступна' : 'Biometrics unavailable',
                ),
                subtitle: Text(
                  ru
                      ? 'Нужен подтверждённый PIN и нативная проверка.'
                      : 'Requires a confirmed PIN and native verification.',
                ),
              ),
            if (state.issue != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: AuthIssueText(issue: state.issue!),
              ),
            FamiliarTile(
              key: const Key('authProfileSignOut'),
              contentPadding: EdgeInsets.zero,
              title: Text(ru ? 'Выйти' : 'Sign out'),
              enabled: !state.busy,
              onTap: state.busy
                  ? null
                  : () => bloc.add(const AuthSignOutRequested()),
            ),
          ],
        );
      },
    );
  }
}
