import 'package:familiar/shared/presentation/familiar_icon.dart';
import '../../../shared/presentation/familiar_progress.dart';
import '../../../shared/presentation/familiar_fields.dart';
import '../../../shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/auth_repository.dart';
import 'auth_bloc.dart';

class AuthCheckingScreen extends StatelessWidget {
  const AuthCheckingScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: FamiliarCircularProgress()));
}

class AuthSignInScreen extends StatefulWidget {
  const AuthSignInScreen({required this.state, super.key});
  final AuthState state;

  @override
  State<AuthSignInScreen> createState() => _AuthSignInScreenState();
}

class _AuthSignInScreenState extends State<AuthSignInScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();

  @override
  void didUpdateWidget(covariant AuthSignInScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.autofillRevision != widget.state.autofillRevision &&
        !widget.state.busy) {
      // The gate has finished/cancelled the native autofill context. Retain
      // the password only while verification is in flight.
      _password.clear();
    }
  }

  @override
  void dispose() {
    _password.clear();
    _password.dispose();
    _username.dispose();
    super.dispose();
  }

  void _signIn() {
    if (widget.state.busy || !(_form.currentState?.validate() ?? false)) return;
    context.read<AuthBloc>().add(
      AuthCredentialsSubmitted(
        username: _username.text,
        password: _password.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final state = widget.state;
    final reset = state.stage == AuthStage.reauth;
    final demoReset = reset && state.session?.isDemo == true;
    final bloc = context.read<AuthBloc>();
    return _AuthLayout(
      title: reset
          ? (ru ? 'Подтверждение личности' : 'Reauthenticate')
          : (ru ? 'Вход в Familiar' : 'Sign in to Familiar'),
      subtitle: reset
          ? (ru
                ? 'Для сброса PIN нужно снова подтвердить вход.'
                : 'Resetting the PIN requires fresh verification.')
          : (ru
                ? 'Подключение аккаунта ещё не настроено. Используйте демо без настоящих данных.'
                : 'Account connection is not configured. Use demo without real credentials.'),
      children: [
        if (!demoReset)
          AutofillGroup(
            // Never save on navigation/dispose. Only the verified auth
            // result can explicitly request native autofill save.
            onDisposeAction: AutofillContextAction.cancel,
            child: Form(
              key: _form,
              child: Column(
                children: [
                  FamiliarFormField(
                    key: const Key('authUsername'),
                    controller: _username,
                    readOnly: state.busy,
                    autofillHints: const [AutofillHints.username],
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: ru ? 'Логин' : 'Username',
                    ),
                    validator: (value) =>
                        value == null ||
                            value.trim().isEmpty ||
                            value.length > 254
                        ? (ru ? 'Введите логин' : 'Enter a username')
                        : null,
                  ),
                  const SizedBox(height: 12),
                  FamiliarFormField(
                    key: const Key('authPassword'),
                    controller: _password,
                    readOnly: state.busy,
                    autofillHints: const [AutofillHints.password],
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _signIn(),
                    decoration: InputDecoration(
                      labelText: ru ? 'Пароль' : 'Password',
                    ),
                    validator: (value) =>
                        value == null || value.isEmpty || value.length > 1024
                        ? (ru ? 'Введите пароль' : 'Enter a password')
                        : null,
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FamiliarFilledButton(
                      key: const Key('authSubmit'),
                      onPressed: state.busy ? null : _signIn,
                      child: Text(
                        reset
                            ? (ru ? 'Подтвердить вход' : 'Verify sign-in')
                            : (ru ? 'Войти' : 'Sign in'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (demoReset)
          FamiliarFilledButton(
            key: const Key('authDemoReauth'),
            onPressed: state.busy
                ? null
                : () => bloc.add(const AuthDemoReauthRequested()),
            child: Text(
              ru ? 'Повторить демо-проверку' : 'Repeat demo verification',
            ),
          ),
        if (!reset)
          FamiliarOutlinedButton(
            key: const Key('authDemoEntry'),
            onPressed: state.busy
                ? null
                : () => bloc.add(const AuthDemoRequested()),
            child: Text(ru ? 'Открыть демо' : 'Enter demo'),
          ),
        if (reset)
          FamiliarTextButton(
            key: const Key('authResetCancel'),
            onPressed: state.busy
                ? null
                : () => bloc.add(const AuthResetCancelled()),
            child: Text(ru ? 'Отмена' : 'Cancel'),
          ),
        if (state.busy) const FamiliarLinearProgress(),
        if (state.issue != null) AuthIssueText(issue: state.issue!),
      ],
    );
  }
}

class AuthPinScreen extends StatefulWidget {
  const AuthPinScreen({required this.state, super.key});
  final AuthState state;

  @override
  State<AuthPinScreen> createState() => _AuthPinScreenState();
}

class _AuthPinScreenState extends State<AuthPinScreen> {
  final _form = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.clear();
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.state.busy || !(_form.currentState?.validate() ?? false)) return;
    final pin = _controller.text;
    _controller.clear();
    context.read<AuthBloc>().add(AuthPinSubmitted(pin));
  }

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final state = widget.state;
    final bloc = context.read<AuthBloc>();
    final locked = state.stage == AuthStage.locked;
    final confirming = state.stage == AuthStage.pinConfirm;
    final isDemo = state.session?.isDemo == true;
    final title = locked
        ? (ru ? 'Familiar заблокирован' : 'Familiar is locked')
        : confirming
        ? (ru ? 'Повторите PIN' : 'Confirm PIN')
        : (ru ? 'Создайте PIN' : 'Create PIN');
    final subtitle = isDemo
        ? (ru
              ? 'Демо PIN из шести цифр действует только в этой сессии. Настоящее защищённое хранилище ещё не подключено.'
              : 'Six-digit demo PIN is in memory only for this session. Protected storage is not connected.')
        : (ru ? 'PIN приложения из шести цифр.' : 'Six-digit app PIN.');
    final retryAt = state.configuration.retryAt;
    return _AuthLayout(
      title: title,
      subtitle: subtitle,
      children: [
        if (!locked || state.configuration.hasPin)
          Form(
            key: _form,
            child: FamiliarFormField(
              key: const Key('authPin'),
              controller: _controller,
              keyboardType: TextInputType.number,
              obscureText: true,
              readOnly: state.busy,
              enableSuggestions: false,
              autocorrect: false,
              // App PIN is not an account password or SMS code.
              autofillHints: null,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: InputDecoration(
                labelText: ru ? 'PIN-код приложения' : 'App PIN',
              ),
              validator: (value) => !validAppPin(value ?? '')
                  ? (ru ? 'Введите шесть цифр' : 'Enter six digits')
                  : null,
            ),
          ),
        if (!locked || state.configuration.hasPin)
          FamiliarFilledButton(
            key: const Key('authPinSubmit'),
            onPressed: state.busy ? null : _submit,
            child: Text(
              locked
                  ? (ru ? 'Разблокировать' : 'Unlock')
                  : confirming
                  ? (ru ? 'Подтвердить PIN' : 'Confirm PIN')
                  : (ru ? 'Далее' : 'Continue'),
            ),
          ),
        if (locked && state.issue == AuthIssue.wrongPin)
          Text(
            ru
                ? 'Осталось попыток: ${state.configuration.remainingAttempts}'
                : 'Attempts left: ${state.configuration.remainingAttempts}',
          ),
        if (locked && retryAt != null)
          Text(
            ru
                ? 'Повтор возможен после ${_clockLabel(retryAt)}.'
                : 'Retry after ${_clockLabel(retryAt)}.',
          ),
        if (locked &&
            state.canUseDemoBiometrics &&
            state.configuration.biometricEnabled)
          FamiliarOutlinedButton(
            key: const Key('authBiometricUnlock'),
            onPressed: state.busy || retryAt != null
                ? null
                : () => bloc.add(const AuthBiometricUnlockRequested()),
            child: Text(ru ? 'Демо-биометрия' : 'Demo biometrics'),
          ),
        if (locked && state.configuration.hasPin)
          FamiliarTextButton(
            key: const Key('authResetPin'),
            onPressed: state.busy
                ? null
                : () => bloc.add(const AuthResetPinRequested()),
            child: Text(ru ? 'Забыли PIN?' : 'Forgot PIN?'),
          ),
        if (confirming)
          FamiliarTextButton(
            key: const Key('authPinBack'),
            onPressed: state.busy
                ? null
                : () => bloc.add(const AuthPinConfirmationCancelled()),
            child: Text(ru ? 'Назад' : 'Back'),
          ),
        if (!locked && !confirming && isDemo && !state.configuration.hasPin)
          FamiliarOutlinedButton(
            key: const Key('authSkipDemoPin'),
            onPressed: state.busy
                ? null
                : () => bloc.add(const AuthSkipDemoPin()),
            child: Text(
              ru ? 'Продолжить демо без PIN' : 'Continue demo without PIN',
            ),
          ),
        FamiliarTextButton(
          key: const Key('authSignOut'),
          onPressed: state.busy
              ? null
              : () => bloc.add(const AuthSignOutRequested()),
          child: Text(ru ? 'Выйти' : 'Sign out'),
        ),
        if (state.busy) const FamiliarLinearProgress(),
        if (state.issue != null) AuthIssueText(issue: state.issue!),
      ],
    );
  }

  String _clockLabel(DateTime value) {
    final local = value.toLocal();
    return [
      local.hour,
      local.minute,
      local.second,
    ].map((part) => part.toString().padLeft(2, '0')).join(':');
  }
}

class AuthIssueText extends StatelessWidget {
  const AuthIssueText({required this.issue, super.key});
  final AuthIssue issue;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final text = switch (issue) {
      AuthIssue.unavailable =>
        ru
            ? 'Вход в аккаунт пока недоступен.'
            : 'Account sign-in is unavailable.',
      AuthIssue.invalidCredentials =>
        ru ? 'Вход не подтверждён.' : 'Sign-in was not verified.',
      AuthIssue.protectionUnavailable =>
        ru
            ? 'Защищённое хранилище недоступно.'
            : 'Protected storage is unavailable.',
      AuthIssue.invalidPin =>
        ru ? 'Нужны шесть цифр.' : 'Six digits are required.',
      AuthIssue.pinMismatch =>
        ru
            ? 'PIN не совпал. Создайте его заново.'
            : 'PINs do not match. Start again.',
      AuthIssue.wrongPin => ru ? 'Неверный PIN.' : 'Incorrect PIN.',
      AuthIssue.lockedOut =>
        ru ? 'Слишком много попыток. Подождите.' : 'Too many attempts. Wait.',
      AuthIssue.biometricCancelled =>
        ru ? 'Демо-проверка отменена.' : 'Demo verification cancelled.',
      AuthIssue.biometricFailed =>
        ru ? 'Демо-проверка не прошла.' : 'Demo verification failed.',
      AuthIssue.failed =>
        ru
            ? 'Не удалось завершить действие.'
            : 'Could not complete the request.',
    };
    return Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}

class _AuthLayout extends StatelessWidget {
  const _AuthLayout({
    required this.title,
    required this.subtitle,
    required this.children,
  });
  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [
                    Color(0xFF22202A),
                    Color(0xFF312635),
                    Color(0xFF232832),
                  ]
                : const [
                    Color(0xFFFFF8EE),
                    Color(0xFFF3F4ED),
                    Color(0xFFE9EFF1),
                  ],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 40)
                      .clamp(0, double.infinity)
                      .toDouble(),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: FamiliarCard(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FamiliarIcon(
                              FamiliarGlyph.lockOutline,
                              color: theme.colorScheme.primary,
                              size: 40,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              title,
                              style: theme.textTheme.headlineSmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(subtitle, textAlign: TextAlign.center),
                            const SizedBox(height: 24),
                            for (final child in children) ...[
                              child,
                              const SizedBox(height: 8),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
