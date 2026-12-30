import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../auth/presentation/auth_bloc.dart';
import 'memory_bloc.dart';

void pushMemoryRoute(BuildContext context, Widget screen) {
  final bloc = context.read<MemoryBloc>();
  final auth = context.read<AuthBloc?>();
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: auth == null
            ? screen
            : BlocProvider.value(
                value: auth,
                child: BlocBuilder<AuthBloc, AuthState>(
                  builder: (_, state) => state.stage == AuthStage.unlocked
                      ? screen
                      : const SizedBox.shrink(),
                ),
              ),
      ),
    ),
  );
}
