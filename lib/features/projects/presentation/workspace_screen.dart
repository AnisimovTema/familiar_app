import '../../../shared/presentation/familiar_controls.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../chat/presentation/chat_bloc.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../../files/domain/files.dart';
import '../../files/presentation/files_bloc.dart';
import '../../files/presentation/files_screen.dart';
import '../../chat/presentation/chat_screen.dart';
import '../../quick_notes/presentation/quick_notes_bloc.dart';
import '../../quick_notes/presentation/quick_notes_screen.dart';
import '../../project_organizer/presentation/project_organizer_read_bloc.dart';
import '../../project_organizer/presentation/project_organizer_read_screen.dart';
import '../../voice/presentation/voice_input_panel.dart';
import '../../exact_plan/data/demo_exact_plan_factory.dart';
import '../../exact_plan/domain/exact_plan.dart';
import '../../exact_plan/domain/exact_plan_lab_ledger.dart';
import '../../exact_plan/presentation/exact_plan_review_bloc.dart';
import '../../exact_plan/presentation/exact_plan_review_screen.dart';
import 'project_overview_screen.dart';
import 'workspace_bloc.dart';
import 'workspace_drawer.dart';

/// Nested scaffold is only for the conversation drawer; the shared bottom
/// navigation still belongs to AppShell. All detail routes are app-owned and
/// AuthGate removes them on lock; no separate navigator or retained overlay.
class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({this.active = true, super.key});
  final bool active;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _drawerOpen = false, _overlayOpen = false;

  Future<void> _pushOverlay(BuildContext context, Route<void> route) async {
    setState(() => _overlayOpen = true);
    final navigator = Navigator.of(context);
    navigator.pop();
    try {
      await navigator.push(route);
    } finally {
      if (mounted) setState(() => _overlayOpen = false);
    }
  }

  @override
  void didUpdateWidget(covariant WorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.active) _scaffoldKey.currentState?.closeDrawer();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = context.read<WorkspaceBloc>();
    final fixtureAccess = context.read<ProjectOrganizerFixtureAccess?>();
    final appAuth = context.read<AuthBloc?>();
    final appSession = appAuth?.state.session;
    if (fixtureAccess != null && appAuth?.state.stage == AuthStage.unlocked) {
      fixtureAccess.observeAppSession(appAuth?.state.session?.id);
    }
    final ru = Localizations.localeOf(context).languageCode == 'ru';
    return BlocBuilder<WorkspaceBloc, WorkspaceState>(
      builder: (context, state) => Scaffold(
        key: _scaffoldKey,
        drawerEnableOpenDragGesture: widget.active,
        backgroundColor: Colors.transparent,
        drawerEdgeDragWidth: 24,
        onDrawerChanged: (open) => setState(() => _drawerOpen = open),
        drawer: WorkspaceDrawer(
          onOpenNotes: (scope) {
            final project = scope.projectId == null
                ? null
                : state.catalog.project(scope.projectId!);
            if (!scope.isPersonal && project == null) return;
            final label = scope.isPersonal
                ? (ru ? 'Личные заметки' : 'Personal notes')
                : project!.title;
            final notes = context.read<QuickNotesBloc>();
            HapticFeedback.selectionClick();
            unawaited(
              _pushOverlay(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => BlocProvider.value(
                    value: notes,
                    child: QuickNotesScreen(scope: scope, scopeLabel: label),
                  ),
                ),
              ),
            );
          },
          onOpenChat: (id) {
            HapticFeedback.selectionClick();
            workspace.add(WorkspaceChatSelected(id));
            Navigator.of(context).pop();
          },
          onOpenProject: (id) {
            final project = state.catalog.project(id);
            if (project == null) return;
            final files = context.read<FilesBloc>();
            final auth = context.read<AuthBloc?>();
            final organizer = fixtureAccess?.forProject(
              id,
              appSessionId: auth?.state.session?.id,
            );
            HapticFeedback.selectionClick();
            unawaited(
              _pushOverlay(
                context,
                MaterialPageRoute<void>(
                  builder: (routeContext) => ProjectOverviewScreen(
                    project: project,
                    chats: state.catalog.chatsForProject(id),
                    onOpenOrganizer: organizer == null
                        ? null
                        : () => openProjectOrganizerFixture(
                            routeContext,
                            organizer,
                            auth,
                          ),
                    onOpenFiles: () => pushFilesRoute(
                      routeContext,
                      files,
                      auth,
                      FileBrowser(
                        project: FileScope.project(id),
                        projectLabel: project.title,
                      ),
                    ),
                    onOpenChat: (chatId) {
                      // Project overview may only activate its own known chats.
                      if (!workspace.isClosed &&
                          state.catalog.chat(chatId)?.projectId == id) {
                        workspace.add(WorkspaceChatSelected(chatId));
                      }
                    },
                  ),
                ),
              ),
            );
          },
        ),
        body: Builder(
          builder: (scaffoldContext) {
            final active = state.activeChat;
            final project = active.projectId == null
                ? null
                : state.catalog.project(active.projectId!);
            return BlocProvider<ChatBloc>.value(
              key: ValueKey(active.id),
              value: workspace.chatBloc(active.id),
              child: ChatScreen(
                key: ValueKey('activeChat:${active.id}'),
                title: active.title,
                canInteractWithDemoReactions: () =>
                    mounted &&
                    widget.active &&
                    !_drawerOpen &&
                    !_overlayOpen &&
                    identical(context.read<WorkspaceBloc>(), workspace) &&
                    !workspace.isClosed &&
                    workspace.state.activeChatId == active.id &&
                    appAuth != null &&
                    identical(context.read<AuthBloc?>(), appAuth) &&
                    !appAuth.isClosed &&
                    appAuth.state.stage == AuthStage.unlocked &&
                    !appAuth.state.busy &&
                    identical(appAuth.state.session, appSession) &&
                    appSession?.isDemo == true,
                onReviewExactPlan: () async {
                  if (_overlayOpen || _drawerOpen || !widget.active) return;
                  // Only deterministic synthetic catalogue positions, never real Core IDs.
                  final fixtureChatId =
                      state.catalog.chats.indexWhere(
                        (chat) => chat.id == active.id,
                      ) +
                      1;
                  if (fixtureChatId < 1) return;
                  FocusScope.of(scaffoldContext).unfocus();
                  final ledger = context.read<ExactPlanLabLedger>();
                  try {
                    final review = DemoExactPlanFactory().create(
                      fixtureChatId: fixtureChatId,
                      russian: ru,
                    );
                    HapticFeedback.selectionClick();
                    setState(() => _overlayOpen = true);
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => BlocProvider(
                          create: (_) => ExactPlanReviewBloc(review, ledger),
                          child: ExactPlanReviewScreen(chatLabel: active.title),
                        ),
                      ),
                    );
                  } on ExactPlanFailure {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        FamiliarSnackBar(
                          content: Text(
                            ru
                                ? 'Демо-план недоступен'
                                : 'Demo plan unavailable',
                          ),
                        ),
                      );
                    }
                  } finally {
                    if (mounted) setState(() => _overlayOpen = false);
                  }
                },
                projectTitle: project?.title,
                voicePanel: VoiceInputPanel(
                  chatId: active.id,
                  active: widget.active && !_drawerOpen && !_overlayOpen,
                ),
                onOpenConversations: () {
                  FocusScope.of(scaffoldContext).unfocus();
                  HapticFeedback.selectionClick();
                  setState(() => _drawerOpen = true);
                  Scaffold.of(scaffoldContext).openDrawer();
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
