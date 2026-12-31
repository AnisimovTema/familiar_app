# Local appearance preference

Profile → Appearance / Оформление selects System, Light or Dark using the
reviewed porcelain/graphite palettes. System follows current platform
brightness. No palette, icon, asset, or font changes. Existing custom controls
retain touch, keyboard and selected-state semantics, including narrow layouts.

## Device preference, not an account setting

The default Android/iOS **offline demo** entry now uses the official
`shared_preferences: 2.5.6` plugin's `SharedPreferencesAsync` API:
Android defaults to DataStore Preferences; iOS uses standard UserDefaults.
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
unconfirmed save and device preference. The official package warns that writes
may reach disk asynchronously; do not place critical or sensitive data here.
A normal mobile process exit after completion and cold relaunch remains the
device acceptance gate. Linux is not activated by default: its resolved backend
may swallow a disk-write failure and cache the value, so only an external file
and fresh-backend/process readback constitute actual Linux disk evidence.

## Dependency and Apple privacy metadata

Official package [Flutter shared_preferences 2.5.6](https://pub.dev/packages/shared_preferences/versions/2.5.6),
BSD-3-Clause, pinned to pub.dev. Resolution added 21 locked dependencies
(including one Flutter SDK package), without replacing/removing any prior
locked dependency or changing approved Flutter/Dart constraints. Resolved
Android 2.5.5 requires minSdk24 (matches Flutter SDK); Foundation2.6.2
requires iOS13 (project iOS15).

The new app-level Runner resource `PrivacyInfo.xcprivacy` declares only two
observed required-reason categories: app-only UserDefaults `CA92.1` for this
preference; app-container FileTimestamp `C617.1` for the previously existing
AppDelegate diagnostic report cleanup using `.contentModificationDateKey`
inside the app's temporary directory. No new file access capability, app
group entitlement, tracking, collected-data flow, or permission. These reasons
are described in [Apple's required-reason documentation](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons).
The resolved upstream Foundation SDK resource is unchanged and declares
`1C8F.1` (app group defaults), whereas our call uses standard app defaults.
This potential upstream reason mismatch remains an independent Apple
archive/privacy report review blocker; an app manifest is not a substitute
for a valid SDK manifest. See [Apple's third-party SDK requirements](https://developer.apple.com/support/third-party-SDK-requirements/).
No native Xcode/Android build, device or App Store acceptance claimed.

## Acceptance

Actual isolated Linux plugin wrote the exact synthetic file; a fresh actual
backend read the expected value. Independent Linux write/read test processes
are recorded separately. Android/iOS official Dart implementations use their
generated Pigeon interfaces in test fixtures, not a physical platform backend.
Tests cover exact key/default options, missing/unknown, wrong type, error
and retry, one-writer coalescing, late initial read, disposal, real widget
state, blocked entry, sign-out and retained project/draft. Existing app
scope/consent/native pairing remain unchanged.
