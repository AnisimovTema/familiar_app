import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../features/auth/presentation/auth_bloc.dart';
import '../features/diagnostics/domain/diagnostics.dart';
import '../features/diagnostics/domain/diagnostic_session_binding.dart';
import '../features/auth/presentation/auth_screens.dart';
import '../features/chat/domain/chat_repository.dart';
import '../features/chat/data/demo_chat_repository.dart';
import '../features/projects/data/demo_workspace_repository.dart';
import '../features/projects/presentation/workspace_bloc.dart';
import '../features/exact_plan/domain/exact_plan_lab_ledger.dart';
import '../features/quick_notes/data/demo_quick_notes_repository.dart';
import '../features/quick_notes/data/demo_async_notes_repository.dart';
import '../features/files/data/demo_file_repository.dart';
import '../features/files/presentation/files_bloc.dart';
import '../features/quick_notes/presentation/quick_notes_bloc.dart';
import '../features/home/domain/home_feed.dart';
import '../features/home/presentation/home_bloc.dart';
import '../features/organizer/data/demo_organizer_repository.dart';
import '../features/organizer/presentation/organizer_bloc.dart';
import '../features/organizer/presentation/organizer_read_bloc.dart';
import '../features/mobile_pairing/presentation/paired_chat_lab_bloc.dart';
import '../features/mobile_pairing/presentation/delegated_read_lab_bloc.dart';
import '../features/schedule/data/demo_schedule_repository.dart';
import '../features/schedule/presentation/schedule_bloc.dart';
import '../features/schedule/presentation/schedule_read_bloc.dart';
import '../features/memory/data/demo_memory_repository.dart';
import '../features/memory/presentation/memory_bloc.dart';
import '../features/development/data/demo_development_repository.dart';
import '../features/development/presentation/development_bloc.dart';
import '../features/runtime_settings/data/demo_runtime_settings_repository.dart';
import '../features/runtime_settings/domain/runtime_settings.dart';
import '../features/runtime_settings/presentation/runtime_settings_bloc.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({
    required this.repository,
    required this.homeFeedRepository,
    required this.unlockedChild,
    this.runtimeModePreviewRepository,
    super.key,
  });
  final ChatRepository repository;
  final HomeFeedRepository homeFeedRepository;
  final Widget unlockedChild;
  final RuntimeModeRepository? runtimeModePreviewRepository;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  PairedChatLabAccess? _pairedChatAccess;
  DelegatedReadLabAccess? _delegatedReadAccess;
  bool _backgrounded = false;
  bool _diagnosticsInactive = false;
  DiagnosticSessionBinding? _diagnostics;
  bool _diagnosticsInitialized = false;
  AuthBloc? _diagnosticsAuth;

  void _syncDiagnostics(AuthBloc auth) {
    // A listener from a replaced provider must never bind its state to the
    // current ring. Authorization also denies the old ring as soon as the
    // provider changes, before the next dependency reconciliation.
    if (!mounted || !identical(context.read<AuthBloc>(), auth)) return;
    if (!identical(_diagnosticsAuth, auth)) {
      _diagnosticsAuth = auth;
      _diagnostics?.update(
        identity: null,
        eligible: false,
        visible: false,
        authorized: () => false,
      );
    }
    final session = auth.state.session;
    bool allowed() =>
        mounted &&
        identical(_diagnosticsAuth, auth) &&
        identical(context.read<AuthBloc>(), auth) &&
        !auth.isClosed &&
        !_backgrounded &&
        !_diagnosticsInactive &&
        identical(auth.state.session, session) &&
        auth.state.stage == AuthStage.unlocked &&
        !auth.state.busy &&
        session?.isDemo == true;
    // No real owner authority is implemented in the current entry. Only the
    // explicitly synthetic session captures volatile scoped diagnostics.
    _diagnostics?.update(
      identity: session,
      eligible: session?.isDemo == true,
      visible: allowed(),
      authorized: allowed,
    );
  }

  void _invalidateDelegatedAccess() {
    // Invalidate the cached instance, even if a replaced provider has not yet
    // delivered its dependency change. Also deny the incoming instance.
    _delegatedReadAccess?.invalidate();
    final current = context.read<DelegatedReadLabAccess?>();
    if (!identical(current, _delegatedReadAccess)) current?.invalidate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_diagnosticsInitialized) {
      _diagnosticsInitialized = true;
      final startup = Diagnostics.active;
      if (startup != null) _diagnostics = DiagnosticSessionBinding(startup);
    }
    _syncDiagnostics(context.watch<AuthBloc>());
    final delegated = context.watch<DelegatedReadLabAccess?>();
    if (!identical(delegated, _delegatedReadAccess)) {
      _delegatedReadAccess?.invalidate();
      _delegatedReadAccess = delegated;
      final state = context.read<AuthBloc>().state;
      if (_backgrounded ||
          (state.session != null && state.stage != AuthStage.unlocked)) {
        delegated?.invalidate();
      } else {
        delegated?.observeAppSession(
          state.session?.id,
          demo: state.session?.isDemo == true,
        );
      }
    }
    final next = context.read<PairedChatLabAccess?>();
    if (!identical(next, _pairedChatAccess)) {
      _pairedChatAccess?.invalidate();
      _pairedChatAccess = next;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _diagnosticsAuth = null;
    _diagnostics?.dispose();
    _pairedChatAccess?.invalidate();
    _delegatedReadAccess?.invalidate();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Inactive also occurs during native auth prompts. Actual backgrounding
    // locks configured sessions without treating a prompt as a background.
    if (state == AppLifecycleState.resumed) {
      _backgrounded = false;
      _diagnosticsInactive = false;
      _syncDiagnostics(context.read<AuthBloc>());
      context.read<AuthBloc>().add(
        const AuthLifecycleChanged(backgrounded: false),
      );
    } else if (state == AppLifecycleState.inactive) {
      // Diagnostic preview is more conservative than app PIN behavior:
      // mask it at inactive before the OS can suspend Flutter frames. This
      // is not a native app-switcher screenshot/privacy guarantee.
      _diagnosticsInactive = true;
      _syncDiagnostics(context.read<AuthBloc>());
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      context.read<PairedChatLabAccess?>()?.invalidate();
      _backgrounded = true;
      _diagnosticsInactive = true;
      _syncDiagnostics(context.read<AuthBloc>());
      _invalidateDelegatedAccess();
      context.read<AuthBloc>().add(
        const AuthLifecycleChanged(backgrounded: true),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<AuthBloc, AuthState>(
          listenWhen: (previous, current) =>
              !identical(previous.session, current.session) ||
              previous.stage != current.stage ||
              previous.busy != current.busy,
          listener: (context, _) => _syncDiagnostics(context.read<AuthBloc>()),
        ),
        BlocListener<AuthBloc, AuthState>(
          listenWhen: (previous, current) =>
              previous.session?.id != current.session?.id,
          listener: (context, state) {
            context.read<PairedChatLabAccess?>()?.observeAppSession(
              state.session?.id,
            );
            // Bind injected fixtures at identity acquisition, not first visit.
            // Sign-out invalidates even a provider whose route never opened.
            context.read<OrganizerReadBloc?>()?.observeAppSession(
              state.session?.id,
            );
            context.read<ScheduleReadBloc?>()?.observeAppSession(
              state.session?.id,
            );
          },
        ),
        BlocListener<AuthBloc, AuthState>(
          listenWhen: (previous, current) =>
              previous.session?.id != current.session?.id ||
              previous.session?.kind != current.session?.kind,
          listener: (context, state) {
            if (state.session?.isDemo != true || _backgrounded) {
              _invalidateDelegatedAccess();
            } else {
              _delegatedReadAccess?.observeAppSession(
                state.session?.id,
                demo: true,
              );
            }
          },
        ),
        BlocListener<AuthBloc, AuthState>(
          listenWhen: (previous, current) =>
              previous.stage == AuthStage.unlocked &&
              current.stage != AuthStage.unlocked,
          listener: (context, _) {
            context.read<PairedChatLabAccess?>()?.invalidate();
            _invalidateDelegatedAccess();
            context.read<OrganizerReadBloc?>()?.clearVisible();
            context.read<ScheduleReadBloc?>()?.clearVisible();
            // All app-owned detail/editor sheets are above this root route.
            // Leave no unlocked overlay visible when the session is gated.
            Navigator.of(context).popUntil((route) => route.isFirst);
          },
        ),
      ],
      child: BlocConsumer<AuthBloc, AuthState>(
        listenWhen: (previous, current) =>
            previous.autofillRevision != current.autofillRevision,
        listener: (_, state) => TextInput.finishAutofillContext(
          shouldSave: state.autofillShouldSave,
        ),
        builder: (context, state) {
          final session = state.session;
          final page = switch (state.stage) {
            AuthStage.checking => const AuthCheckingScreen(),
            AuthStage.signedOut || AuthStage.reauth => AuthSignInScreen(
              key: ValueKey(state.stage),
              state: state,
            ),
            AuthStage.pinCreate || AuthStage.pinConfirm || AuthStage.locked =>
              AuthPinScreen(key: ValueKey(state.stage), state: state),
            AuthStage.unlocked => widget.unlockedChild,
          };
          if (session == null) return page;
          final russian = Localizations.localeOf(context).languageCode == 'ru';
          // The unlocked content isn't mounted/rendered while locked. The demo
          // chat state is retained only inside the same session scope, and is
          // disposed on sign-out. Real transport is not connected here.
          return MultiBlocProvider(
            key: ValueKey(session.id),
            providers: [
              RepositoryProvider(create: (_) => ExactPlanLabLedger()),
              if (session.isDemo)
                BlocProvider(
                  create: (_) => RuntimeSettingsBloc(
                    widget.runtimeModePreviewRepository ??
                        const DemoRuntimeModeRepository(),
                    const DemoLocalAsrSettingsRepository(),
                  ),
                ),
              BlocProvider(
                create: (_) => WorkspaceBloc(
                  DemoWorkspaceRepository(russian: russian),
                  widget.repository.runtimeType == DemoChatRepository
                      ? DemoChatRepository()
                      : widget.repository,
                  DemoChatRepository(),
                  enableDemoReceipts: session.isDemo,
                  enableDemoReactions: session.isDemo,
                ),
              ),
              BlocProvider(
                create: (context) => FilesBloc(
                  DemoFileRepository(
                    projectIds: context
                        .read<WorkspaceBloc>()
                        .state
                        .catalog
                        .projects
                        .map((project) => project.id),
                  ),
                  enableDemoManagement: session.isDemo,
                ),
              ),
              BlocProvider(
                create: (context) => QuickNotesBloc(
                  DemoAsyncNotesRepository(
                    DemoQuickNotesRepository(
                      projectIds: context
                          .read<WorkspaceBloc>()
                          .state
                          .catalog
                          .projects
                          .map((project) => project.id),
                      russian: russian,
                    ),
                  ),
                ),
              ),
              BlocProvider(
                create: (_) =>
                    DevelopmentBloc(DemoDevelopmentRepository(russian: russian))
                      ..add(const DevelopmentStarted()),
              ),
              BlocProvider(
                create: (_) =>
                    MemoryBloc(DemoMemoryRepository(russian: russian))
                      ..add(const MemoryStarted()),
              ),
              BlocProvider(
                create: (_) =>
                    ScheduleBloc(DemoScheduleRepository(russian: russian))
                      ..add(const ScheduleStarted()),
              ),
              BlocProvider(
                create: (_) =>
                    OrganizerBloc(DemoOrganizerRepository(russian: russian))
                      ..add(const OrganizerStarted()),
              ),
              BlocProvider(
                create: (_) =>
                    HomeBloc(widget.homeFeedRepository)
                      ..add(const HomeStarted()),
              ),
            ],
            child: page,
          );
        },
      ),
    );
  }
}
