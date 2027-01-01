# Local diagnostic reports (first slice)

The app startup installs framework-error, root-isolate PlatformDispatcher,
BLoC, and navigation observers. The demo profile and blocked connection entry
expose **Diagnostics** using existing Familiar controls. The app only retains bounded in-memory rings (160 events, max 48 KiB including JSON). A blocked connection/pre-auth boot report is not a signed-in session report. Entering the authenticated demo shell irreversibly discards its startup ring; only an explicit synthetic demo session gets a new volatile ring. A real owner session has diagnostics disabled in this slice because no real trusted account authority is implemented.
No network call, server address, microphone capture, clipboard capture or
automatic clipboard write, account identifier, state/payload serialization
or direct message-to-ChatGPT feature is added. Only a separate, explicit
**Copy reviewed report** tap makes Familiar programmatically write the
displayed JSON to the clipboard.

The report schema contains source version (currently the pinned pubspec
0.1.0+1, not a platform build-number lookup), build mode, UTC timestamp, severity,
local sequence/optional event correlation and a fixed enum. BLoC and action
types are allowlisted compile-time names, not values; unexpected/obfuscated
types are "unknown". Correlation is best effort within this process, not a
remote request ID or security evidence. Navigation records operation/tab,
not arbitrary route names or arguments. Framework/uncaught/BLoC errors keep
only bounded (12) allowlisted Familiar package file/line frames. Coordinates must fit the pinned
source file line count and maximum UTF-16 width; columns are checked then
discarded. A forged in-range source location is not proof of provenance. Raw
exception strings, method names, external paths, URLs or foreign package stack
frames are never included. Other isolate/native crashes, events before startup,
and caught errors without BLoC reporting need future explicit integrations.
Existing framework/engine default error handling is preserved; system/debugger
output outside this report is not claimed redacted. Obfuscated AOT may omit
file/line information; no fabricated stack when unavailable.

The exact snapshot is displayed as selectable JSON and is frozen until Refresh or invalidation. Clear, scope suspension/replacement, or logger retirement invalidates every existing preview and its captured button generation; stale callbacks and late OS result status cannot expose or re-export a different report. Explicit re-review is required after resume/clear in any other open view. An OS action already dispatched by a valid explicit tap cannot be recalled by Dart on later lock/signout; do not claim remote deletion or delivery.
Share opens an explicit OS chooser with the exact displayed bytes: no recipient
preselected, automatic upload or transmission. iOS UIActivityViewController
shares a file under a private temporary directory and deletes it on completion.
Android uses a nonexported, read-grant-only FileProvider limited to a dedicated
app cache subdirectory. Native temporary files are bounded to eight; eligible
stale generated reports are removed on later export (OS may also clear cache).
An app crash can leave a temporary export until cleanup. Clear clears the
local in-memory ring and correlation, not a report already shared or retained
by an external destination. Export unavailable/cancel/error is not reported as
a delivered report. The actual AuthGate owns the synthetic session ring via the exact in-memory AuthSession object, not a username/account ID or persisted token. Sign-out, replacement or root disposal retires and erases the prior ring and correlations. Lock, busy auth, app inactive/background suspend recording/review and invalidate the displayed preview; a resumed same demo session may retain its own bounded volatile history, but must explicitly Refresh before a new share/copy. The gate predicate denies access synchronously from current auth state even before widget rebuild. No native app-switcher screenshot/privacy guarantee. The blocked connection boot ring remains redacted and separate without owner authority. The installed framework/root-isolate callbacks only record into their original boot scope while it is active; a process-wide uncaught error without session provenance is **not** attributed to an account. BLoC and route instance ownership established at creation/push; old or unbound instances cannot write into replacement session. Scoped logging after lock may include delayed work of the same still-authorized session, never a previous session. No persistent storage or recovered snapshots, real owner account, actual account switch or trusted device key/backup/restart acceptance. A durable retained codec remains a separate default-disabled future design, not wired or loaded. Native owner identity, bounded protected device storage, generation-bound retention/clear/revoke, and real acceptance are independent gates.

No additional Flutter package, protocol/authority or runtime change. Native
method-channel caller is the trusted installed Dart application; the native
bridge validates size/type/foreground and fixed local path, not an independent
cryptographic schema or proof of human consent. Do not expose it as an external
IPC or network endpoint. Native
bridge source is currently a draft pending Xcode/Android build and physical
iOS/Android sheet/receipt tests. Flutter tests verify exact reviewed bytes on
the mock method channel, actual build entry/demo navigation and privacy/bounds.

When an approved source file changes, run
`dart tool/update_diagnostic_bounds.dart` from the repository root, followed
by `dart format lib/features/diagnostics/domain/diagnostic_allowlists.dart`.
The generator only refreshes existing approved paths; review additions
separately. The bounds regression checks the exact repository version.

## Explicit clipboard fallback

Only Android and iOS app runners exist in this repository; no Windows or
Web runner/file-save dependency is currently shipped. On any supported
Flutter target, **Copy reviewed report** invokes Flutter's existing
Clipboard.setData only after a separate tap, with the exact frozen displayed
JSON. Failure of OS file sharing never triggers clipboard automatically.
The device's clipboard history/cloud sync may retain copies; a warning is
shown before copying. The app does not paste, transmit or select a recipient.
Copy failure offers manual text selection, and a successful API call is not
a delivery receipt. Neither refresh nor clear copies anything. Physical OS
clipboard policy/behavior is not claimed tested by the Flutter mock.

## Native share lifecycle acceptance (not executed)

Use only a fresh synthetic QA installation, synthetic diagnostic events and a
controlled local/offline receiving app. No personal report, external service,
or arbitrary recipient is necessary. Record device/OS/build, exact reviewed
JSON byte length/SHA-256 (without printing its contents), chooser outcome,
temporary entry count and URI read results where the platform test harness
can observe them through its own authorized test APIs. Do not inspect other
apps' private files or clipboard. A chooser opening is not a delivery receipt.

### Android: repeated cancel, retry and recipient lifetime

Source-derived limitation in the current draft: MainActivity creates a new
random `report-<uuid>.json` in the dedicated cache folder *before* opening the
chooser. There is no chooser completion/recipient-read callback that proves
a file is no longer needed. Each later invocation removes eligible generated
files older than one hour, then refuses if total folder entries are eight or
more. Thus, on a fresh empty cache and absent OS cleanup or other intervening
events, eight immediate successful chooser launches/cancellations can consume
all eight slots even though nothing was sent; the ninth can be refused until
normal cleanup makes capacity available. This is a source-derived availability
limitation, not a measured physical-device result. The separate explicit
clipboard fallback remains available.

- [ ] Verify ordinary explicit share with one synthetic snapshot: chooser
  opens, local controlled receiver can read exact authorized JSON, only
  dedicated content URI with read grant is offered, no path outside the
  configured cache path or write grant, and no UI claim of delivery.
- [ ] On a fresh empty dedicated QA cache, hold the preview unchanged; open
  and cancel the chooser without selecting a recipient, then repeat promptly
  (up to eight accepted launches, no hour elapsed). Record actual cache count,
  whether each launch returned and whether the app remained usable. Do not
  equate a successful launch with a send.
- [ ] Immediately retry the same preview for a ninth launch. If all eight
  entries remain, verify safe refusal with the ordinary share failure message;
  do not clear application data, revoke unrelated URI grants, delete a file
  that a receiver might still need, or force cleanup to manufacture a pass.
  OS cleanup or a foreground restriction can change the observed count.
- [ ] After any cancel/failure, verify that Familiar neither captures nor
  automatically writes clipboard content. Use a harmless test sentinel on
  the test device, not real user clipboard data. Tap **Copy reviewed report**
  separately and confirm the exact frozen JSON arrives in the OS clipboard
  through a controlled local test; neither share failure, Refresh nor Clear
  should trigger a clipboard write. On permission denial, expect manual text
  selection; no claim anything was sent. OS history/sync may retain copies.
- [ ] With a controlled recipient and one synthetic report, verify read access
  during actual consumption and a delayed-read scenario, including a later
  normal share when a previous generated file becomes eligible for existing
  age-based cleanup. If a valid recipient can still need that file after the
  age threshold, classify this as an unresolved lifecycle/availability issue;
  never delete an active file/grant yourself to complete the test.
- [ ] Following ordinary OS/age cleanup, test retry with an unchanged and a
  refreshed preview separately; verify exact bytes selected by each explicit
  action. No promise of immediate retry if the cap remains exhausted.

Possible future refinement, deliberately **not implemented** in this draft:
reuse an existing immutable report only after independently proving it is an
owned plain regular file inside the exact private cache root and comparing
its complete bytes to the explicitly reviewed snapshot; do not rely on a
filename/digest alone. Never overwrite, revoke or remove a file a receiver
may still read, never expand FileProvider URI scope or the bounded entry
cap, and never reuse a different snapshot. Reusing an identical URI does not
by itself prove completion or safe age-based retirement. A reviewed native
lifecycle design and real delayed-recipient/cancel tests are prerequisites.
Until then prefer explicit copy when share capacity is exhausted.

### iOS: cancellation and clipboard

- [ ] Open the share sheet with a synthetic report and cancel without selecting
  a destination. Verify completion-driven cleanup of the owned temporary
  export, no delivery claim, and immediate explicit retry of the same preview.
- [ ] Share only to a controlled local receiver and verify exact snapshot
  bytes and cleanup timing after it has consumed the file. Check iPad popover
  and foreground restrictions separately; no actual hardware result is
  asserted in this draft.
- [ ] Repeat the explicit clipboard checks above: unchanged test sentinel
  after cancel/failure, exact reviewed JSON only on separate Copy tap, no
  automatic write or application read of unrelated clipboard content.

### Volatile scope: provider and callback replacement

The session authorization additionally binds the actual AuthBloc provider
identity; replacing a provider retires the old ring even while that old bloc
still reports an unlocked demo session. Old report bytes and pending action
callbacks are invalidated synchronously. An open obsolete diagnostics route
shows an unavailable state; when retirement is during another route's build,
its visual update is scheduled after that frame. This is not a native screen
mask or OS clipboard revocation guarantee. Tab and Home-to-chat callbacks
retain their originating auth/session/ring and reject stale/disposed callbacks
before recording or changing selection. Report entry callbacks likewise deny
unmounted contexts. No real owner authorization or durable retention added.

## Cubit coverage (state-free)
Existing session-owned Cubit controllers (files, demo transfers, runtime settings and scoped read previews) now contribute a `blocTransition` event from onChange using their original instance binding. Only the closed known controller type is included; no event/action, state, old/new values, correlation, body, result or exception payload is exported. Regular Bloc still records onEvent/onTransition and is not double-counted. The root-created appearance Cubit and any boot/unbound/old session instance cannot write into a replacement ring. This does not log every gesture or caught failure, and does not claim successful business operation; it is a local state-change breadcrumb. Retained durable codec is not wired and would require separate compatibility review before accepting new allowlisted names. Native sharing, real owner account and storage remain unverified; no automatic sending.
