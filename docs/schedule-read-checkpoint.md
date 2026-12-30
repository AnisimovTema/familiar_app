# Core schedule read-only lab v0.13

This independent branch is based on frozen Foundation `c972b2a6e8ae43190aa63e046cb40caead402c4e`. The default app remains synthetic demo. Explicit fixture injection opens a separate read-only profile route, not a calendar provider or production feature. App PIN/biometrics do not grant Core authority. A route cannot retain its visible snapshot when closed/locked or follow a sign-out into a new app session. Fixture scope stamp and paired session identity fence outstanding reads.

## Proven source semantics

- Exact personal owner-provenance rows only; project, guest, unknown provenance, and chat-only grants do not authorize schedule. No write, provider, event permission, notification, model or scheduler operation.
- GET `/v1/mobile/schedule/personal/reminders`, `/events`, `/calendar` (combined local data only, each row once), and `/reminders/{id}` or `/events/{id}`. Explicit `schedule_scope` grant. The existing pinned-loopback P-256 pairing transport remains closed, no public host or arbitrary path.
- Stored reminder due becomes *reminder trigger*. Stored event due becomes *event start*. Pending/delivered event reminder at the start is the only supported linked trigger. Planned event has none; cancelled event loses original mode, thus unknown. Delivered means stored chat delivery state, not user seen or push notification. Source zone is fixed legacy UTC+03:00, not an IANA zone; UTC timestamp is validated with exact six fractional digits and +00:00 suffix. Paired source-zone calendar-day filters are inclusive/exclusive and do not infer today's date.
- Exact cursor bytes are opaque canonical unpadded base64url; ascending due ordering and stable unique IDs (raw source time is more precise than projected microseconds, so equal projected time need not prove ID order). Pagination bounded 20 by default, max100 per request, max1000 display. Typed invalidation/error, no automatic retry; detail 404 rechecks one exact collection to distinguish missing record from grant revoke.
- `deadline_date`, `recurrence`, `end_at` are null by contract. No manufactured midnight, duration, all-day record, repeat, title-suffix automation, or external provider-publication state. Date-only domain type reserved for explicit future data, not synthesized from this contract. UI states calendar integration unavailable, no edit/create/delete/notification controls.

## Reproducible verification

Cloud Linux, Flutter 3.47.5 exact pinned SDK and dependencies, analyzer/test gates. Actual isolated Python Core fixture command path supplied through three opt-in environment variables; test hashes the source before launch and never emits bootstrap/secret material:

```sh
export FAMILIAR_SCHEDULE_TLS_PYTHON=/path/to/python3
export FAMILIAR_SCHEDULE_TLS_HARNESS=/path/to/core/tests/mobile_schedule_tls_harness.py
export FAMILIAR_SCHEDULE_TLS_HARNESS_SHA256=de0522d8f1ff053babeb7b20600f0b756ef2c3a62e28765baa5cb5abd8e6f793
flutter test --no-pub test/mobile_schedule_core_https_test.dart --reporter expanded
```

Exact Python service SHA256 `7b96b7f9e23a374791b958aebf96814f863692aac3cee700a62207618e38df0e`; seed SHA256 `e7a88b5a43c08c2cd84ee8d64c5500c089179d20a089d77ab0166c298c68041d`. Actual Dart 2/2 verified over pinned TLS: eight exact owner records, denied project/unknown/guest details, owner-proposal origin, source-zone date filter, event/trigger roles, pagination and combined uniqueness, schedule-only revoke preserving chat and device revoke. Both private child processes stopped/disposed and exited zero. No live Core or user data involved.

**Pending:** desktop offline; cloud Android SDK unavailable. No Android APK or physical iOS/Android build/run claimed for this branch. Existing Foundation remains frozen. Device/owner-authorized production activation and external calendar integration are separate future decisions; do not merge on the basis of fixture tests alone.
