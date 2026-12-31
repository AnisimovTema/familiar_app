import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'diagnostic_allowlists.dart';

enum DiagnosticEvent {
  startup,
  flutterError,
  uncaughtError,
  blocEvent,
  blocTransition,
  blocError,
  routePush,
  routePop,
  routeReplace,
  routeRemove,
  tabHome,
  tabChat,
  tabProfile,
}

/// Session-local ring. Never accepts arbitrary log messages, event values,
/// exception strings, raw route names, URLs, request/response data or IDs.
class Diagnostics extends ChangeNotifier {
  Diagnostics({DateTime Function()? clock, this.capacity = 160})
    : _clock = clock ?? DateTime.now {
    if (capacity < 1 || capacity > 160) throw ArgumentError('capacity');
  }
  static const int maxBytes = 48 * 1024;
  static const String sourceVersion = '0.1.0+1';
  final DateTime Function() _clock;
  final int capacity;
  final _entries = Queue<String>();
  int _entryBytes = 0;
  String get _header =>
      '{"schema":1,"source_version":"$sourceVersion","mode":"${kReleaseMode
          ? "release"
          : kProfileMode
          ? "profile"
          : "debug"}","entries":[\n';
  var _correlations = Expando<int>();
  int _seq = 0;
  static Diagnostics? active;
  bool _retired = false, _suspended = false;
  bool Function()? _authorization;
  int _reviewRevision = 0;
  int get reviewRevision => _reviewRevision;
  bool get available {
    if (_retired || _suspended) return false;
    try {
      return _authorization?.call() ?? true;
    } catch (_) {
      return false;
    }
  }

  bool canReview(int revision) => available && revision == _reviewRevision;

  /// Volatile same-session suspension, no new events or access until the
  /// exact gate is eligible again. Invalidate every existing frozen preview.
  void scopeAccess({
    required bool visible,
    required bool Function() authorized,
  }) {
    if (_retired) return;
    _authorization = authorized;
    if (_suspended == !visible) return;
    _suspended = !visible;
    _reviewRevision++;
    notifyListeners();
  }

  /// Irreversible discard at replaced/sign-out/owner-disallowed scope.
  void retire() {
    if (_retired) return;
    _retired = true;
    _authorization = null;
    _erase();
    _reviewRevision++;
    notifyListeners();
  }

  static String _safeType(Object? value) {
    final name = value?.runtimeType.toString();
    return safeTypes.contains(name) ? name! : 'unknown';
  }

  /// Keep only known package source file + bounded line; NEVER retain column.
  /// An in-range frame is not cryptographic stack provenance.
  /// never symbols, exception text, URLs, external paths or arbitrary frames.
  static List<String> frames(StackTrace? trace) {
    if (trace == null) return const [];
    final text = trace.toString();
    final limited = text.length > 16384 ? text.substring(0, 16384) : text;
    final result = <String>[];
    final frame = RegExp(
      r'^#\d{1,5}\s+[^\r\n]{0,256}\(package:familiar/([a-zA-Z0-9_/.]+):(\d{1,6}):(\d{1,5})\)$',
    );
    for (final line in limited.split('\n').take(80)) {
      final match = frame.firstMatch(line.trimRight());
      if (match == null) continue;
      final bounds = safeFileBounds[match[1]];
      if (bounds == null) continue;
      final sourceLine = int.parse(match[2]!);
      final column = int.parse(match[3]!);
      if (sourceLine < 1 ||
          sourceLine > bounds.$1 ||
          column < 1 ||
          column > bounds.$2) {
        continue;
      }
      result.add('${match[1]}:$sourceLine');
      if (result.length == 12) break;
    }
    return result;
  }

  void record(
    DiagnosticEvent event, {
    Object? bloc,
    Object? action,
    StackTrace? stack,
  }) {
    if (!available) return;
    // All exceptions and state payloads are intentionally excluded.
    final sequence = ++_seq;
    final row = <String, Object>{
      'seq': sequence,
      'time_utc': _clock().toUtc().toIso8601String(),
      'event': event.name,
      'severity': switch (event) {
        DiagnosticEvent.flutterError ||
        DiagnosticEvent.uncaughtError ||
        DiagnosticEvent.blocError => 'error',
        _ => 'info',
      },
      if (bloc != null) 'bloc': _safeType(bloc),
      if (action != null) 'action': _safeType(action),
      if (stack != null) 'frames': frames(stack),
    };
    if (action != null && safeTypes.contains(action.runtimeType.toString())) {
      // Only a sequence-derived local correlation; not a user/device/chat ID.
      if (event == DiagnosticEvent.blocEvent) _correlations[action] = sequence;
      final id = _correlations[action];
      if (id != null) row['correlation'] = id;
    }
    final encoded = jsonEncode(row);
    _entries.add(encoded);
    _entryBytes += utf8.encode(encoded).length + 2;
    // The comma/newline budget slightly overestimates the actual report.
    while (_entries.length > capacity ||
        _entryBytes + utf8.encode(_header).length + 3 > maxBytes) {
      _entryBytes -= utf8.encode(_entries.removeFirst()).length + 2;
    }
  }

  String snapshot() => '$_header${available ? _entries.join(',\n') : ''}\n]}';

  void clear() {
    if (!available) return;
    _erase();
    _reviewRevision++;
    notifyListeners();
  }

  void _erase() {
    _entries.clear();
    _entryBytes = 0;
    _correlations = Expando<int>();
  }
}
