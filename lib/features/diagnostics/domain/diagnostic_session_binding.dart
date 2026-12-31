import 'diagnostics.dart';

/// Opt-in to the installed *volatile* diagnostic logger at the actual app
/// gate. The boot ring is never a session ring. No account IDs in report bytes,
/// storage, network, real owner authority or durable codec integration here.
/// The identity is a non-secret in-memory object owned by the AuthGate.
final class DiagnosticSessionBinding {
  DiagnosticSessionBinding(Diagnostics startup) {
    if (identical(Diagnostics.active, startup)) Diagnostics.active = null;
    startup.retire();
  }
  Object? _identity;
  Diagnostics? _log;
  bool _disposed = false;
  bool _retiredByOtherBinding = false;

  void update({
    required Object? identity,
    required bool eligible,
    required bool visible,
    required bool Function() authorized,
  }) {
    if (_disposed || _retiredByOtherBinding) return;
    // Never overwrite another app/root's install (test or future host).
    if (Diagnostics.active != null && !identical(Diagnostics.active, _log)) {
      _retiredByOtherBinding = true;
      _retire();
      return;
    }
    if (!eligible || identity == null) {
      _retire();
      return;
    }
    if (!identical(_identity, identity)) {
      _retire();
      _identity = identity;
      _log = Diagnostics();
      // Set authorization before publishing the ring to global observers.
      final log = _log!;
      log.scopeAccess(
        visible: visible,
        authorized: () =>
            !_disposed &&
            identical(_log, log) &&
            identical(Diagnostics.active, log) &&
            authorized(),
      );
      Diagnostics.active = log;
    } else {
      final log = _log!;
      log.scopeAccess(
        visible: visible,
        authorized: () =>
            !_disposed &&
            identical(_log, log) &&
            identical(Diagnostics.active, log) &&
            authorized(),
      );
    }
  }

  void _retire() {
    final old = _log;
    _log = null;
    _identity = null;
    if (old != null && identical(Diagnostics.active, old)) {
      Diagnostics.active = null;
    }
    old?.retire();
  }

  void dispose() {
    _disposed = true;
    _retire();
  }
}
