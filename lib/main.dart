import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app/build_config.dart';
import 'features/diagnostics/domain/diagnostics.dart';
import 'features/diagnostics/data/diagnostic_observers.dart';
import 'app/build_entry.dart';
import 'features/appearance/data/appearance_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installDiagnostics(Diagnostics());
  final config = FamiliarBuildConfig.parse(
    nativeFlavor: appFlavor,
    declaredFlavor: const String.fromEnvironment('FAMILIAR_FLAVOR'),
    origin: const String.fromEnvironment('FAMILIAR_CORE_ORIGIN'),
    protocol: const String.fromEnvironment('FAMILIAR_CORE_PROTOCOL'),
  );
  // Only current mobile targets use device preferences by default. A blocked
  // connection entry stays blocked and never opens this store.
  final mobile =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  runApp(
    buildFamiliarEntry(
      config,
      appearanceStore: config.offlineDemo && mobile
          ? SharedPreferencesAppearanceStore()
          : null,
    ),
  );
}
