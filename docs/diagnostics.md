# Local diagnostic reports (first slice)

The app startup installs framework-error, root-isolate PlatformDispatcher,
BLoC, and navigation observers. The demo profile and blocked connection entry
expose **Diagnostics** using existing Familiar controls. The app only retains
a bounded in-memory session ring (160 events, max 48 KiB including JSON).
No network call, server address, microphone capture, clipboard, account
identifier, state/payload serialization or direct message-to-ChatGPT feature
is added.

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

The exact snapshot is displayed as selectable JSON and is frozen until Refresh.
Share opens an explicit OS chooser with the exact displayed bytes: no recipient
preselected, automatic upload or transmission. iOS UIActivityViewController
shares a file under a private temporary directory and deletes it on completion.
Android uses a nonexported, read-grant-only FileProvider limited to a dedicated
app cache subdirectory. Native temporary files are bounded to eight; eligible
stale generated reports are removed on later export (OS may also clear cache).
An app crash can leave a temporary export until cleanup. Clear clears the
local in-memory ring and correlation, not a report already shared or retained
by an external destination. Export unavailable/cancel/error is not reported as
a delivered report. Existing auth gate hides profile diagnostics on lock;
this is a process-session log, not account-scoped durable history. Future
real multi-account support needs explicit session reset policy and review.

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
