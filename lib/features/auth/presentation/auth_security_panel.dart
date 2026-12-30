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
        return Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: Text(ru ? 'Защита приложения' : 'App protection'),
                subtitle: Text(
                  state.configuration.hasPin
                      ? (ru ? 'PIN установлен' : 'PIN configured')
                      : (ru ? 'PIN не установлен' : 'No PIN configured'),
                ),
              ),
              if (state.configuration.hasPin)
                ListTile(
                  key: const Key('authLockNow'),
                  title: Text(ru ? 'Заблокировать' : 'Lock now'),
                  enabled: !state.busy,
                  onTap: state.busy
                      ? null
                      : () => bloc.add(const AuthLockRequested()),
                )
              else
                ListTile(
                  key: const Key('authSetPin'),
                  title: Text(ru ? 'Создать демо PIN' : 'Set demo PIN'),
                  enabled: !state.busy,
                  onTap: state.busy
                      ? null
                      : () => bloc.add(const AuthSetPinRequested()),
                ),
              if (state.canUseDemoBiometrics)
                SwitchListTile(
                  key: const Key('authBiometricEnable'),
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
                ListTile(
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
              ListTile(
                key: const Key('authProfileSignOut'),
                title: Text(ru ? 'Выйти' : 'Sign out'),
                enabled: !state.busy,
                onTap: state.busy
                    ? null
                    : () => bloc.add(const AuthSignOutRequested()),
              ),
            ],
          ),
        );
      },
    );
  }
}
