import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/build_config.dart';
import 'app/build_entry.dart';

void main() {
  final config = FamiliarBuildConfig.parse(
    nativeFlavor: appFlavor,
    declaredFlavor: const String.fromEnvironment('FAMILIAR_FLAVOR'),
    origin: const String.fromEnvironment('FAMILIAR_CORE_ORIGIN'),
    protocol: const String.fromEnvironment('FAMILIAR_CORE_PROTOCOL'),
  );
  runApp(buildFamiliarEntry(config));
}
