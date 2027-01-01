import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/build_config.dart';
import 'features/diagnostics/domain/diagnostics.dart';
import 'features/diagnostics/data/diagnostic_observers.dart';
import 'app/build_entry.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installDiagnostics(Diagnostics());
  final config = FamiliarBuildConfig.parse(
    nativeFlavor: appFlavor,
    declaredFlavor: const String.fromEnvironment('FAMILIAR_FLAVOR'),
    origin: const String.fromEnvironment('FAMILIAR_CORE_ORIGIN'),
    protocol: const String.fromEnvironment('FAMILIAR_CORE_PROTOCOL'),
  );
  runApp(buildFamiliarEntry(config));
}
