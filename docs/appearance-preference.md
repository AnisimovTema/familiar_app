# Local appearance preference

Profile → Appearance / Оформление selects System, Light or Dark using the
reviewed porcelain/graphite palettes. System follows current platform
brightness. No palette, icon, asset, or font changes. Existing custom controls
retain touch, keyboard and selected-state semantics, including narrow layouts.

## Device preference, not an account setting

The default Android/iOS **offline demo** entry now uses an app-owned,
fixed-purpose method channel `tech.restoreinternet.familiar/appearance_preference_v1`.
Android uses private SharedPreferences with a serial background commit; iOS uses
standard app-only UserDefaults. Native channels are installed only in the exact
demo bundle/package. The wire exposes only `read` with no arguments and `write`
with one closed mode string; no arbitrary key, suite, group or bulk operations.
Only the exact namespaced key `familiar.appearance.mode.v1` is read/written,
with closed values `system`, `light`, `dark`. No keys are enumerated or
cleared. No PIN, auth, token, identity, chat, diagnostic or server data goes
through this adapter. No app-account synchronization or network request;
platform app-backup/restore policies still apply. Other platforms and test
roots without an injected store explicitly remain process-local. The blocked
connection entry remains blocked, System and does not access the preference
store.

The root MaterialApp, navigator, route observer, AuthBloc, session, active chat
and draft are retained across changes. On a fresh running app System is used
until the preference read returns; missing/unknown is System and a failed
read is visible. A user's explicit choice beats a stale initial read, even
when that choice is System. Appearance applies immediately while a write is
pending. Only one store operation is in flight, pending selections coalesce
to the newest value, old success/failure cannot mark a newer choice complete,
and failed save remains visibly unconfirmed with explicit retry. Sign-out or
PIN lock does not reset a non-account display preference; stale/locked/disposed
profile callbacks cannot initiate a write. In-flight platform calls cannot be
recalled on process teardown, but no late callback starts a further write.

A platform call returning is not a crash-durability guarantee. The UI does not
claim a verified on-disk write; it distinguishes loading, saving, read failure,
unconfirmed save and device preference. No critical or sensitive data belongs
here. A normal mobile process exit after completion and cold relaunch remains
the device acceptance gate. Linux is not activated by default.

## Apple privacy metadata

The prior third-party preference plugin was removed: its exact Foundation
2.6.2 resource declares App Group reason `1C8F.1`, not applicable to our
standard app-private use. No SDK manifest was edited and no App Group was
enabled. Dependency manifest and lock are restored byte-for-byte to the
previous main baseline; no other feature uses that plugin.
The app-level Runner resource `PrivacyInfo.xcprivacy` declares only two
observed required-reason categories: app-only UserDefaults `CA92.1` for this
preference; app-container FileTimestamp `C617.1` for existing diagnostic
report cleanup. No new file access capability, app group entitlement,
tracking, collected-data flow or permission.

## Acceptance

Dart tests use the exact app-owned method channel wire with an isolated
synthetic mock, not real native storage. Tests cover closed arguments, missing
or unknown values, wrong type, error and retry, serialized writes, late initial
read, disposal, actual widget state, blocked entry, sign-out and retained
project/draft. Native simulator build and cold-relaunch acceptance are separate
and require actual evidence. No physical iOS/Android or App Store acceptance
claimed. Existing app scope/consent/native pairing remain unchanged.
