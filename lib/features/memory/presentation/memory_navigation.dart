import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../auth/presentation/auth_bloc.dart';
import '../../development/presentation/development_bloc.dart';
import 'memory_bloc.dart';

void pushMemoryRoute(BuildContext context, Widget screen) {
  final bloc = context.read<MemoryBloc>();
  final auth = context.read<AuthBloc?>();
  final development = context.read<DevelopmentBloc?>();
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: bloc),
          if (development != null) BlocProvider.value(value: development),
          if (auth != null) BlocProvider.value(value: auth),
        ],
        child: auth == null
            ? screen
            : BlocBuilder<AuthBloc, AuthState>(
                builder: (_, state) => state.stage == AuthStage.unlocked
                    ? screen
                    : const SizedBox.shrink(),
              ),
      ),
    ),
  );
}
