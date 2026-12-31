import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../features/chat/data/demo_chat_repository.dart';
import '../shared/presentation/familiar_editorial.dart';
import '../shared/presentation/glass_panel.dart';
import 'app.dart';
import '../features/appearance/data/appearance_store.dart';
import '../features/diagnostics/domain/diagnostics.dart';
import '../features/diagnostics/data/diagnostic_observers.dart';
import '../features/diagnostics/presentation/diagnostic_screen.dart';
import '../shared/presentation/familiar_controls.dart';
import 'build_config.dart';

/// No real repository/auth/session can be created through this entry yet.
Widget buildFamiliarEntry(
  FamiliarBuildConfig config, {
  AppearanceStore? appearanceStore,
}) => config.offlineDemo
    ? FamiliarApp(
        repository: DemoChatRepository(),
        appearanceStore: appearanceStore,
      )
    : _BlockedConnectionApp(config: config);

class _BlockedConnectionApp extends StatelessWidget {
  const _BlockedConnectionApp({required this.config});
  final FamiliarBuildConfig config;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Familiar',
    navigatorObservers: [DiagnosticNavigationObserver()],
    debugShowCheckedModeBanner: false,
    theme: FamiliarApp.themeFor(Brightness.light),
    darkTheme: FamiliarApp.themeFor(Brightness.dark),
    supportedLocales: const [Locale('ru'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: _BlockedConnectionScreen(config: config),
  );
}

class _BlockedConnectionScreen extends StatelessWidget {
  const _BlockedConnectionScreen({required this.config});
  final FamiliarBuildConfig config;

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reason = switch (config.issue) {
      BuildConfigIssue.flavor =>
        ru
            ? 'Не совпадает выбранное окружение сборки.'
            : 'The build environment does not match.',
      BuildConfigIssue.endpoint =>
        ru
            ? 'Требуется корректный HTTPS-адрес сервера.'
            : 'A valid HTTPS server origin is required.',
      BuildConfigIssue.protocol =>
        ru
            ? 'Не указан поддерживаемый целевой протокол.'
            : 'The supported target protocol has not been specified.',
      BuildConfigIssue.demoNetwork =>
        ru
            ? 'Демо не принимает сетевую конфигурацию.'
            : 'Demo does not accept network configuration.',
      BuildConfigIssue.none =>
        ru
            ? 'Защищённое подключение и привязка устройства ещё не готовы.'
            : 'Secure connection and device pairing are not ready yet.',
    };
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? FamiliarEditorialTheme.darkCanvasStops
                : FamiliarEditorialTheme.lightCanvasStops,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: GlassPanel(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Familiar · ${config.flavor?.name ?? '—'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        ru ? 'Нет подключения' : 'Not connected',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      Text(reason),
                      const SizedBox(height: 8),
                      Text(
                        ru
                            ? 'Демо не будет запущено автоматически. Данные не отправляются.'
                            : 'Demo will not start automatically. No data is sent.',
                      ),
                      if (Diagnostics.active case final log?)
                        FamiliarButton(
                          kind: FamiliarButtonKind.outline,
                          onPressed: () {
                            if (!context.mounted ||
                                !identical(Diagnostics.active, log) ||
                                !log.available) {
                              return;
                            }
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => DiagnosticScreen(log: log),
                              ),
                            );
                          },
                          child: Text(ru ? 'Диагностика' : 'Diagnostics'),
                        ),
                    ],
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
