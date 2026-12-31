import 'package:flutter_bloc/flutter_bloc.dart';

/// Visual preference for this running app only. No account data, persistence,
/// remote authority or OS appearance changes.
enum AppearanceMode { system, light, dark }

class AppearanceCubit extends Cubit<AppearanceMode> {
  AppearanceCubit() : super(AppearanceMode.system);

  void select(AppearanceMode mode) {
    if (!isClosed && state != mode) emit(mode);
  }
}
