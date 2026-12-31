import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/diagnostics.dart';

void installDiagnostics(Diagnostics log) {
  Diagnostics.active = log;
  final oldFlutter = FlutterError.onError;
  final oldPlatform = PlatformDispatcher.instance.onError;
  FlutterError.onError = (details) {
    try {
      log.record(DiagnosticEvent.flutterError, stack: details.stack);
    } catch (_) {}
    // Preserve Flutter's existing reporting behavior; this logger never emits raw
    // exceptions. OS/debugger output is outside the exported report.
    oldFlutter?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    try {
      log.record(DiagnosticEvent.uncaughtError, stack: stack);
    } catch (_) {}
    return oldPlatform?.call(error, stack) ?? false;
  };
  Bloc.observer = DiagnosticBlocObserver(log);
  log.record(DiagnosticEvent.startup);
}

class DiagnosticBlocObserver extends BlocObserver {
  DiagnosticBlocObserver(this.log);
  final Diagnostics log;
  @override
  void onEvent(Bloc bloc, Object? event) {
    try {
      log.record(DiagnosticEvent.blocEvent, bloc: bloc, action: event);
    } catch (_) {}
    super.onEvent(bloc, event);
  }

  @override
  void onTransition(Bloc bloc, Transition transition) {
    try {
      log.record(
        DiagnosticEvent.blocTransition,
        bloc: bloc,
        action: transition.event,
      );
    } catch (_) {}
    super.onTransition(bloc, transition);
  }

  @override
  void onError(BlocBase bloc, Object error, StackTrace stackTrace) {
    try {
      log.record(DiagnosticEvent.blocError, bloc: bloc, stack: stackTrace);
    } catch (_) {}
    super.onError(bloc, error, stackTrace);
  }
}

class DiagnosticNavigationObserver extends NavigatorObserver {
  void _log(DiagnosticEvent e) {
    try {
      Diagnostics.active?.record(e);
    } catch (_) {}
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log(DiagnosticEvent.routePush);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log(DiagnosticEvent.routePop);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _log(DiagnosticEvent.routeReplace);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log(DiagnosticEvent.routeRemove);
}
