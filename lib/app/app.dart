import 'package:familiar/shared/presentation/familiar_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../features/chat/domain/chat_repository.dart';
import '../features/appearance/presentation/appearance_cubit.dart';
import '../features/appearance/data/appearance_store.dart';
import '../features/diagnostics/domain/diagnostics.dart';
import '../features/diagnostics/data/diagnostic_observers.dart';
import '../features/auth/data/demo_auth_repository.dart';
import '../features/auth/data/demo_pin_protection_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/auth_bloc.dart';
import 'auth_gate.dart';
import '../features/projects/presentation/workspace_screen.dart';
import '../features/projects/presentation/workspace_bloc.dart';
import '../features/organizer/presentation/organizer_screen.dart';
import '../features/home/data/demo_home_feed_repository.dart';
import '../features/home/domain/home_feed.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/runtime_settings/domain/runtime_settings.dart';
import '../shared/presentation/glass_navigation.dart';
import '../shared/presentation/familiar_editorial.dart';

class FamiliarApp extends StatefulWidget {
  const FamiliarApp({
    required this.repository,
    this.authRepository,
    this.pinProtection,
    this.biometricRepository,
    this.homeFeedRepository,
    this.runtimeModePreviewRepository,
    this.appearanceStore,
    super.key,
  });
  final ChatRepository repository;
  final AuthRepository? authRepository;
  final PinProtectionRepository? pinProtection;
  final BiometricRepository? biometricRepository;
  final HomeFeedRepository? homeFeedRepository;
  final AppearanceStore? appearanceStore;

  /// Only injected synthetic previews; no production connection is supported.
  final RuntimeModeRepository? runtimeModePreviewRepository;

  static ThemeData themeFor(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final palette = FamiliarEditorialTheme.forBrightness(brightness);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: FamiliarEditorialTheme.brandSeed,
          brightness: brightness,
        ).copyWith(
          primary: palette.accent,
          onPrimary: dark
              ? FamiliarEditorialTheme.darkFoundationSurface
              : Colors.white,
          onSurface: palette.primary,
          onSurfaceVariant: palette.secondary,
          outline: palette.meta,
          outlineVariant: palette.divider,
          secondaryContainer: palette.selection,
          onSecondaryContainer: palette.primary,
          surface: dark
              ? FamiliarEditorialTheme.darkFoundationSurface
              : FamiliarEditorialTheme.lightFoundationSurface,
          surfaceContainer: dark
              ? FamiliarEditorialTheme.darkCardSurface
              : FamiliarEditorialTheme.lightContainerSurface,
          surfaceContainerHighest: dark
              ? const Color(0xFF3D3E40)
              : FamiliarEditorialTheme.lightContainerHighSurface,
          surfaceContainerLowest: dark
              ? null
              : FamiliarEditorialTheme.lightCardSurface,
          surfaceContainerLow: dark
              ? null
              : FamiliarEditorialTheme.lightFoundationSurface,
          surfaceContainerHigh: dark
              ? null
              : FamiliarEditorialTheme.lightCanvasStops.last,
          surfaceTint: dark ? null : Colors.transparent,
        );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    final type = base.textTheme;
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    final inputShape = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return base.copyWith(
      extensions: [palette],
      textTheme: type.copyWith(
        headlineSmall: type.headlineSmall?.copyWith(
          fontSize: 26,
          fontWeight: FontWeight.w600,
          height: 1.18,
        ),
        titleLarge: type.titleLarge?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          height: 1.24,
        ),
        titleMedium: type.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          height: 1.30,
        ),
        bodyMedium: type.bodyMedium?.copyWith(
          fontSize: 15,
          height: 1.40,
          letterSpacing: 0,
        ),
        bodySmall: type.bodySmall?.copyWith(
          fontSize: 13,
          height: 1.35,
          letterSpacing: 0,
        ),
      ),
      focusColor: scheme.primary.withValues(alpha: .18),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: controlShape,
          minimumSize: const Size(48, 48),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: controlShape,
          minimumSize: const Size(48, 48),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: controlShape,
          minimumSize: const Size(48, 44),
        ),
      ),
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        color: dark
            ? FamiliarEditorialTheme.darkCardSurface
            : FamiliarEditorialTheme.lightCardSurface,
        margin: const EdgeInsets.symmetric(vertical: 4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        border: inputShape.copyWith(
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: inputShape.copyWith(
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: inputShape.copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        errorBorder: inputShape.copyWith(
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: inputShape.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
      ),
    );
  }

  @override
  State<FamiliarApp> createState() => _FamiliarAppState();
}

class _FamiliarAppState extends State<FamiliarApp> {
  late final _appearance = AppearanceCubit(store: widget.appearanceStore);
  // Retain the observer across theme changes; an appearance preference must
  // not create a new navigator or discard existing route ownership.
  final _navigationObserver = DiagnosticNavigationObserver();

  @override
  void dispose() {
    _appearance.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _appearance,
      child: BlocBuilder<AppearanceCubit, AppearanceMode>(
        builder: (context, mode) => MaterialApp(
          title: 'Familiar',
          navigatorObservers: [_navigationObserver],
          debugShowCheckedModeBanner: false,
          theme: FamiliarApp.themeFor(Brightness.light),
          darkTheme: FamiliarApp.themeFor(Brightness.dark),
          themeMode: switch (mode) {
            AppearanceMode.system => ThemeMode.system,
            AppearanceMode.light => ThemeMode.light,
            AppearanceMode.dark => ThemeMode.dark,
          },
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: BlocProvider(
            create: (_) => AuthBloc(
              widget.authRepository ?? DemoAuthRepository(),
              widget.pinProtection ?? DemoPinProtectionRepository(),
              widget.biometricRepository ?? UnavailableBiometricRepository(),
            )..add(const AuthStarted()),
            child: AuthGate(
              repository: widget.repository,
              homeFeedRepository:
                  widget.homeFeedRepository ?? DemoHomeFeedRepository(),
              runtimeModePreviewRepository: widget.runtimeModePreviewRepository,
              unlockedChild: const AppShell(),
            ),
          ),
        ),
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 1;
  final _contentKey = GlobalKey();
  void _select(
    int index,
    AuthBloc auth,
    AuthSession? session,
    Diagnostics? log,
  ) {
    if (!mounted ||
        !identical(context.read<AuthBloc>(), auth) ||
        auth.isClosed ||
        auth.state.stage != AuthStage.unlocked ||
        auth.state.busy ||
        !identical(auth.state.session, session) ||
        !identical(Diagnostics.active, log) ||
        (log != null && !log.available) ||
        index < 0 ||
        index > 2 ||
        index == _index) {
      return;
    }
    log?.record(
      [
        DiagnosticEvent.tabHome,
        DiagnosticEvent.tabChat,
        DiagnosticEvent.tabProfile,
      ][index],
    );
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final dark = Theme.of(context).brightness == Brightness.dark;
    final auth = context.read<AuthBloc>();
    final session = auth.state.session;
    final log = Diagnostics.active;
    void select(int index) => _select(index, auth, session, log);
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
          child: LayoutBuilder(
            builder: (context, constraints) {
              final rail =
                  constraints.maxWidth >= 760 &&
                  MediaQuery.textScalerOf(context).scale(14) <= 21;
              final content = IndexedStack(
                key: _contentKey,
                index: _index,
                children: [
                  ExcludeFocus(
                    excluding: _index != 0,
                    child: BlocBuilder<WorkspaceBloc, WorkspaceState>(
                      buildWhen: (previous, current) =>
                          previous.activeChatId != current.activeChatId,
                      builder: (context, workspace) {
                        final chat = workspace.activeChat;
                        final projectId = chat.projectId;
                        return HomeScreen(
                          onOpenChat: () => select(1),
                          onOpenOrganizer: () => openOrganizer(context),
                          activeChatTitle: chat.title,
                          activeProjectTitle: projectId == null
                              ? null
                              : workspace.catalog.project(projectId)?.title,
                        );
                      },
                    ),
                  ),
                  ExcludeFocus(
                    excluding: _index != 1,
                    child: WorkspaceScreen(active: _index == 1),
                  ),
                  ExcludeFocus(
                    excluding: _index != 2,
                    child: const ProfileScreen(),
                  ),
                ],
              );
              final nav = GlassNavigation(
                axis: rail ? Axis.vertical : Axis.horizontal,
                selectedIndex: _index,
                onSelected: select,
                destinations: [
                  GlassDestination(
                    id: 'home',
                    icon: FamiliarGlyph.homeOutlined,
                    selectedIcon: FamiliarGlyph.home,
                    label: ru ? 'Главная' : 'Home',
                  ),
                  GlassDestination(
                    id: 'chat',
                    icon: FamiliarGlyph.chatBubbleOutline,
                    selectedIcon: FamiliarGlyph.chatBubble,
                    label: ru ? 'Чат' : 'Chat',
                  ),
                  GlassDestination(
                    id: 'profile',
                    icon: FamiliarGlyph.personOutline,
                    selectedIcon: FamiliarGlyph.person,
                    label: ru ? 'Профиль' : 'Profile',
                  ),
                ],
              );
              return rail
                  ? Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
                          child: nav,
                        ),
                        Expanded(child: content),
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(child: content),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                          child: nav,
                        ),
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}
