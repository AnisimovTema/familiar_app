import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/presentation/auth_bloc.dart';
import 'files_bloc.dart';

String fileText(BuildContext context, String en, String ru) =>
    Localizations.localeOf(context).languageCode == 'ru' ? ru : en;

/// Same auth-owned route for file list, viewer, preview and local exchange.
/// AuthGate removes these routes on lock; denied sessions never open them.
void pushFilesRoute(
  BuildContext context,
  FilesBloc bloc,
  AuthBloc? auth,
  Widget page,
) {
  if (bloc.isClosed ||
      (auth != null && auth.state.stage != AuthStage.unlocked)) {
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: auth == null
            ? page
            : BlocProvider.value(
                value: auth,
                child: BlocBuilder<AuthBloc, AuthState>(
                  builder: (_, state) => state.stage == AuthStage.unlocked
                      ? page
                      : const SizedBox.shrink(),
                ),
              ),
      ),
    ),
  );
}
