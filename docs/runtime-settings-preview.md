# Runtime mode and local speech settings — preview

The Profile screen opens **Runtime and voice** for a demo session only. The
session-scoped BLoC and typed ports are the UX contract, not production
authorization or a real model manager. Switching previews cannot load/unload a
model, start a call, checkpoint a real job, schedule a timer or touch the
existing chat/organizer data.

- Maid and Agent are the display names for explicit preview mode choices.
  Backend wire identifiers remain `assistant` and `maximum`; no migration. An async operation
  retains the last confirmed mode until a typed response arrives. During
  transition the UI displays a loading state and a call-unavailable reason.
- A failed-load reply can report Maid (wire Assistant) explicitly restored or recovery
  blocked. Blocked means no current active mode is confirmed; both choices are
  unselected, the last confirmed preview is shown as history, ordinary
  settings are disabled and only explicit Maid recovery can proceed.
  The retry must confirm the wire Assistant mode. Unverified or mismatched results do not
  produce a successful switch. These are all synthetic status/receipt examples.
- Idle-return duration is a preview preference (5, 10, 15, 30 min or off).
  There is no client-side idle timer or automatic model activation.
- TinyASR opt-in stores a session-only demo preference. The status explicitly
  remains model not bundled, microphone permission not requested, no audio
  collected. Even an injected incorrect ready/granted reply is rejected.
- Route closure or backgrounding fences pending preview results; PIN lock
  closes the route, and sign-out destroys the session provider. Confirmed
  preferences remain available when reopening the same demo session.

## Future Core integration (not implemented)

Use Core's authenticated, explicit owner/device scope and a verified transition
contract rather than the legacy global transport. Core is authoritative for
active mode, actual model load, voice-call readiness and reason, outstanding
job identity/checkpoint receipt, transition error and recovery. A transition
must preserve unfinished conversation/task state, and failed load after voice
unload must either report verified Assistant restoration (display Maid) or a blocked recovery.
Do not infer success from a UI selection or assume the previous model remains
loaded. Reconcile the current transition/status after resume, lock or transport
loss; do not retry an uncertain transition blindly. Idle return belongs to Core
and must not interrupt active work. A production adapter requires independent
permission and real integration tests.

## Future TinyASR platform bridge (not implemented)

1. Verify the official TinyASR upstream model/version, license and asset
   provenance/hash; consider only a model supported by the actual CPU benchmark.
   No model pack or binary is shipped by this preview.
2. Keep inference local. Evaluate a Rust library exposing a narrow stable C ABI
   to Dart FFI with opaque handles, explicit create/load, bounded input,
   text/partial/final result, cancel and dispose. No custom crypto, raw
   foreign pointer ownership exposed to UI or plugin execution. Pin and audit
   build toolchain and native binaries; verify Android ABI/iOS target builds
   on appropriate toolchains.
3. Platform owner permission and capability belong to a separate native adapter:
   request microphone permission only after a specific user-initiated capture
   action and opt-in, report granted/denied/restricted/unavailable independently
   from model availability. No background capture by default, no automatic
   permission prompt on settings open, no simulated permission as grant.
4. Only after a verified model-load result, platform permission and explicit
   capture action should voice capture deliver local PCM to ASR. Scope every
   output to its own session/chat/turn and reject stale callbacks after cancel,
   lock or sign-out. No automatic transcript transmission or retained audio by
   default; stop/dispose on cancellation. Local ASR must not infer or authorize
   Core actions.
5. Native readiness and permissions remain unavailable until actual device
   smoke tests and benchmark, with a verified fallback. The mock interface
   here is deliberately incapable of recording, loading, or issuing a
   permission request.
