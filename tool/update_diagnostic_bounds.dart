// Developer-only generator. Run from repository root with Dart.
// Only updates bounds of existing, explicitly approved source paths.
// New paths require a separate reviewed allowlist edit.
import 'dart:io';

import 'package:familiar/features/diagnostics/domain/diagnostic_allowlists.dart';

void main() {
  const relative = 'lib/features/diagnostics/domain/diagnostic_allowlists.dart';
  final target = File(relative);
  final existing = target.readAsStringSync();
  const marker = 'const safeFileBounds = <String, (int, int)>{';
  final offset = existing.indexOf(marker);
  if (offset < 0 || existing.indexOf(marker, offset + marker.length) >= 0) {
    throw StateError('Expected exactly one bounds declaration');
  }
  final output = StringBuffer(existing.substring(0, offset))..writeln(marker);
  for (final name in safeFileBounds.keys) {
    if (name.contains('..') ||
        !RegExp(r'^[a-zA-Z0-9_]+(?:/[a-zA-Z0-9_]+)*/?[a-zA-Z0-9_.]*\.dart$')
            .hasMatch(name)) {
      throw StateError('Unexpected approved source path');
    }
    final lines = File('lib/$name').readAsLinesSync();
    final maxWidth = lines.fold<int>(
      0,
      (max, line) => line.length > max ? line.length : max,
    );
    output.writeln("  '$name': (${lines.length}, ${maxWidth + 1}),");
  }
  output.writeln('};');
  target.writeAsStringSync(output.toString());
}
