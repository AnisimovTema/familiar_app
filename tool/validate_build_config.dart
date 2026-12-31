import 'dart:io';

import 'package:familiar/app/build_config.dart';

/// Deliberately only three non-secret keys. Values are never logged.
void main(List<String> args) {
  void fail() {
    stderr.writeln('Invalid non-secret Familiar build configuration.');
    exitCode = 1;
  }

  if (args.length != 1) {
    fail();
    return;
  }
  final values = <String, String>{};
  const allowed = {
    'FAMILIAR_FLAVOR',
    'FAMILIAR_CORE_ORIGIN',
    'FAMILIAR_CORE_PROTOCOL',
  };
  try {
    for (final raw in File(args.single).readAsLinesSync()) {
      if (raw.trim().isEmpty || raw.trimLeft().startsWith('#')) continue;
      final separator = raw.indexOf('=');
      if (separator <= 0) {
        fail();
        return;
      }
      final key = raw.substring(0, separator);
      if (!allowed.contains(key) || values.containsKey(key)) {
        fail();
        return;
      }
      values[key] = raw.substring(separator + 1);
    }
    final flavor = values['FAMILIAR_FLAVOR'] ?? '';
    final config = FamiliarBuildConfig.parse(
      declaredFlavor: flavor,
      origin: values['FAMILIAR_CORE_ORIGIN'] ?? '',
      protocol: values['FAMILIAR_CORE_PROTOCOL'] ?? '',
    );
    if (flavor.isEmpty || config.issue != BuildConfigIssue.none) {
      fail();
      return;
    }
    stdout.writeln(
      'Non-secret build configuration valid. Real connection remains unavailable.',
    );
  } on Exception {
    fail();
  }
}
