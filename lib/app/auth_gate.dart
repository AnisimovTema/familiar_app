import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../features/auth/presentation/auth_bloc.dart';
import '../features/auth/presentation/auth_screens.dart';
import '../features/chat/domain/chat_repository.dart';
import '../features/chat/presentation/chat_bloc.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({
    required this.repository,
    required this.unlockedChild,
    super.key,
  });
  final ChatRepository repository;
  final Widget unlockedChild;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Inactive also occurs during native auth prompts. Actual backgrounding
    // locks configured sessions without treating a prompt as a background.
    if (state == AppLifecycleState.resumed) {
      context.read<AuthBloc>().add(
        const AuthLifecycleChanged(backgrounded: false),
      );
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      context.read<AuthBloc>().add(
        const AuthLifecycleChanged(backgrounded: true),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listenWhen: (previous, current) =>
          previous.autofillRevision != current.autofillRevision,
      listener: (_, state) =>
          TextInput.finishAutofillContext(shouldSave: state.autofillShouldSave),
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
        // The unlocked content isn't mounted/rendered while locked. The demo
        // chat state is retained only inside the same session scope, and is
        // disposed on sign-out. Real transport is not connected here.
        return BlocProvider(
          key: ValueKey(session.id),
          create: (_) => ChatBloc(widget.repository),
          child: page,
        );
      },
    );
  }
}
