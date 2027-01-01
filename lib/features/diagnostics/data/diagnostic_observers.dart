import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/diagnostics.dart';

void installDiagnostics(Diagnostics log) {
  final previous = Diagnostics.active;
  Diagnostics.active = log;
  if (previous != null && !identical(previous, log)) previous.retire();
  log.scopeAccess(
    visible: true,
    authorized: () => identical(Diagnostics.active, log),
  );
  final oldFlutter = FlutterError.onError;
  final oldPlatform = PlatformDispatcher.instance.onError;
  FlutterError.onError = (details) {
    try {
      if (identical(Diagnostics.active, log)) {
        log.record(DiagnosticEvent.flutterError, stack: details.stack);
      }
    } catch (_) {}
    // Preserve Flutter's existing reporting behavior; this logger never emits raw
    // exceptions. OS/debugger output is outside the exported report.
    oldFlutter?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    try {
      if (identical(Diagnostics.active, log)) {
        log.record(DiagnosticEvent.uncaughtError, stack: stack);
      }
    } catch (_) {}
    return oldPlatform?.call(error, stack) ?? false;
  };
  Bloc.observer = DiagnosticBlocObserver(log);
  log.record(DiagnosticEvent.startup);
}

class DiagnosticBlocObserver extends BlocObserver {
  DiagnosticBlocObserver(this.log);
  final Diagnostics log;
  final _owners = Expando<Diagnostics>();
  @override
  void onCreate(BlocBase bloc) {
    // Associate the actual BLoC instance with its creation scope, not with
    // whatever account happens to be active when an old future completes.
    _owners[bloc] = Diagnostics.active;
    super.onCreate(bloc);
  }

  Diagnostics? _current(BlocBase bloc) {
    final owner = _owners[bloc];
    return identical(owner, Diagnostics.active) ? owner : null;
  }

  @override
  void onEvent(Bloc bloc, Object? event) {
    try {
      _current(bloc)
          ?.record(DiagnosticEvent.blocEvent, bloc: bloc, action: event);
    } catch (_) {}
    super.onEvent(bloc, event);
  }

  @override
  void onTransition(Bloc bloc, Transition transition) {
    try {
      _current(bloc)?.record(
        DiagnosticEvent.blocTransition,
        bloc: bloc,
        action: transition.event,
      );
    } catch (_) {}
    super.onTransition(bloc, transition);
  }

  @override
  void onChange(BlocBase bloc, Change change) {
    // Cubit emits changes without Bloc events/transitions. Record only the
    // existing state-free transition category and controller type, using its
    // original scope. Regular Bloc already has onTransition; don't double log.
    if (bloc is Cubit) {
      try {
        _current(bloc)?.record(DiagnosticEvent.blocTransition, bloc: bloc);
      } catch (_) {}
    }
    super.onChange(bloc, change);
  }

  @override
  void onError(BlocBase bloc, Object error, StackTrace stackTrace) {
    try {
      _current(bloc)
          ?.record(DiagnosticEvent.blocError, bloc: bloc, stack: stackTrace);
    } catch (_) {}
    super.onError(bloc, error, stackTrace);
  }
}

class DiagnosticNavigationObserver extends NavigatorObserver {
  final _routes = Expando<Diagnostics>();
  void _log(Route<dynamic> route, DiagnosticEvent e) {
    try {
      final owner = _routes[route];
      if (identical(owner, Diagnostics.active)) owner?.record(e);
    } catch (_) {}
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes[route] = Diagnostics.active;
    _log(route, DiagnosticEvent.routePush);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log(route, DiagnosticEvent.routePop);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) _routes[newRoute] = Diagnostics.active;
    if (oldRoute != null) _log(oldRoute, DiagnosticEvent.routeReplace);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log(route, DiagnosticEvent.routeRemove);
}
