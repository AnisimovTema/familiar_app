import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../auth/presentation/auth_bloc.dart';
import 'development_bloc.dart';
import 'development_labels.dart';

void pushDevelopmentRoute(BuildContext context, Widget screen) {
  final bloc = context.read<DevelopmentBloc>();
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

class DevelopmentFailure extends StatelessWidget {
  const DevelopmentFailure({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      devText(
        context,
        'Local demo change could not be completed. Check the current version, status and required fields.',
        'Локальное изменение не выполнено. Проверь версию, статус и обязательные поля.',
      ),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}
