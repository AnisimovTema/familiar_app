import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../features/chat/domain/chat_repository.dart';
import '../features/auth/data/demo_auth_repository.dart';
import '../features/auth/data/demo_pin_protection_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/auth_bloc.dart';
import 'auth_gate.dart';
import '../features/projects/presentation/workspace_screen.dart';
import '../features/home/data/demo_home_feed_repository.dart';
import '../features/home/domain/home_feed.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../shared/presentation/glass_navigation.dart';

class FamiliarApp extends StatelessWidget {
  const FamiliarApp({
    required this.repository,
    this.authRepository,
    this.pinProtection,
    this.biometricRepository,
    this.homeFeedRepository,
    super.key,
  });
  final ChatRepository repository;
  final AuthRepository? authRepository;
  final PinProtectionRepository? pinProtection;
  final BiometricRepository? biometricRepository;
  final HomeFeedRepository? homeFeedRepository;

  ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF896579),
          brightness: brightness,
        ).copyWith(
          surface: dark ? const Color(0xFF211E27) : const Color(0xFFFFFAF6),
        );
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.transparent,
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        color: dark ? const Color(0xFF302B36) : const Color(0xFFFFFCF9),
        margin: const EdgeInsets.symmetric(vertical: 4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Familiar',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: ThemeMode.system,
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: BlocProvider(
        create: (_) => AuthBloc(
          authRepository ?? DemoAuthRepository(),
          pinProtection ?? DemoPinProtectionRepository(),
          biometricRepository ?? UnavailableBiometricRepository(),
        )..add(const AuthStarted()),
        child: AuthGate(
          repository: repository,
          homeFeedRepository: homeFeedRepository ?? DemoHomeFeedRepository(),
          unlockedChild: const AppShell(),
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

  @override
  Widget build(BuildContext context) {
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    final dark = Theme.of(context).brightness == Brightness.dark;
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
                    Color(0xFFFFEEF2),
                    Color(0xFFE9E9F7),
                  ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: IndexedStack(
                  index: _index,
                  children: [
                    HomeScreen(onOpenChat: () => setState(() => _index = 1)),
                    WorkspaceScreen(active: _index == 1),
                    const ProfileScreen(),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                child: GlassNavigation(
                  selectedIndex: _index,
                  onSelected: (index) => setState(() => _index = index),
                  destinations: [
                    GlassDestination(
                      id: 'home',
                      icon: Icons.home_outlined,
                      selectedIcon: Icons.home,
                      label: ru ? 'Главная' : 'Home',
                    ),
                    GlassDestination(
                      id: 'chat',
                      icon: Icons.chat_bubble_outline,
                      selectedIcon: Icons.chat_bubble,
                      label: ru ? 'Чат' : 'Chat',
                    ),
                    GlassDestination(
                      id: 'profile',
                      icon: Icons.person_outline,
                      selectedIcon: Icons.person,
                      label: ru ? 'Профиль' : 'Profile',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
