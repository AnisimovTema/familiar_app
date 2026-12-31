# Familiar paired chat · isolated Incubator integration

Base: merged main `7b8a411b50ad2b352d58b49bc29c0d6bc27d4678` (includes reviewed integration PR26). This is the first actual Flutter control → pinned TLS → Core mock → Flutter reply test for the already-reviewed pairing protocol. It does **not** make a production account or remote connection available.

## Authenticated synthetic boundary

- Reuse the existing P-256 owner-lab exchange, opaque volatile bearer, pinned CA/hostname, numeric loopback HTTPS only, exact session/device/generation, abort and expiry/revoke handling. No permissive TLS callback, legacy/global route fallback, token logging, action approval or production key/credential storage.
- Explicit `enableMockTextFixture: true` only in an independently supplied test client. Default is false; chat.read/owner-approved fixture grants and exact returned `mock:true, actions_allowed:false` capability are additionally required. Read-only and unlisted chats cannot send. Nonmock inference is not enabled. Local app unlock is a UI lifetime fence, never an owner grant or pairing proof.
- Use only existing v0.5 synthetic text routes: GET chat list/history/capability; POST exact `{client_id,text}` and GET same known turn. One immutable registered random ID; exact Unicode/size validation; reject forged/replayed/foreign intents and changed timestamp/correlation, malformed fields, nonmock/action-enabled snapshots or fabricated receipt fields. Strict 200-terminal versus 202-pending status. Bounded in-memory ledger, explicit same-ID status query only; no POST replay, automatic polling, generation retry, history insertion or delivered/read inference. Definitive status errors are not an uncertain delivery. Revoke/protocol/expiry hides old state; nonmock or unsupported scope denies.
- A separate developer-injected `PairedChatLabAccess` exposes Profile → Paired chat fixture only when a paired fixture is supplied. Ordinary app startup remains demo only, without an entry or configuration toggle. Display actual scoped stored history separately from synthetic conversation reply; no action buttons. Use existing Familiar controls, light/dark theme, accessible scrolling and RU/EN copy.
- Background, app lock, sign-out, route/app disposal and invalidation close the lab locally, clear all transcript/intent/input and prevent reusing an unopened fixture in a different app session. Caller must obtain a fresh owner-lab pairing to reopen; local close is not a claim of remote revocation.

## Actual independent source-only fixture

The authorized v0.5 harness originally SHA256 `f569220ac8741b8a95f08be6a9921976efbf9dcc6f374b5db734f4eb9c86458e` was reconstructed in an isolated cloud workspace using the verified source-only v0.13 Core lineage ZIP SHA256 `2a4de738e12f872791c31fc0fc16c925e87ad89f6ce0ee09d8b0f474e6c15faa`. No Core source changes or backend files are included in this repository. The test-only harness variant SHA256 `a996e3d861abe0f556e03d767d93ae8dd36258566cbaf5aab08af8a9b9e53f81` differs only by Uvicorn lifespan OFF, explicit synthetic Store initialization via the established fixture initializer, and assertion that no Runtime workers/model were started. The tested text transport is deterministic `MockTextTransport`, not actual Ollama/LLM inference. Loopback ephemeral port, isolated synthetic DB and registry, private child pipes, no bootstrap or bearer in output, verified stop/dispose/exit and empty runtime directory. No source or data from a live service, scheduler, model, actual account or user device.

Explicit test environment only:

```sh
FAMILIAR_CORE_TLS_PYTHON=/approved/test/python \
FAMILIAR_CORE_TLS_HARNESS=/approved/synthetic/mobile_tls_harness.py \
FAMILIAR_CORE_TLS_HARNESS_SHA256=a996e3d861abe0f556e03d767d93ae8dd36258566cbaf5aab08af8a9b9e53f81 \
  fvm flutter test --no-pub test/mobile_pairing_core_https_test.dart
```

These tests verify the exact harness SHA before spawning it. Do not copy fixture credentials or CA to the operating system trust store or use the fixture as a public service. The widget test scopes a standard real HttpClient only to the fixture client creation; no trust bypass, no global default HTTP override. Native physical device, real user owner enrollment, Core runtime/transport authorization, protected key and token storage, actual inference, sender-bound renewal/refresh, action authority, and authenticated production delivery/read proof remain separate requirements.

## Verification

Flutter 3.47.5 / Dart 3.13.4: enforced offline lockfile resolution, clean analyzer, focused codec/UI tests 6/6, complete offline regression 453 passed plus 24 existing/opt-in skips. Exact isolated TLS fixture suite 11/11 passed, including actual profile entry → granted chat → actual stored message → text input/send → exact deterministic Core reply rendered by Flutter; the separate app-state test confirms stored Core history unchanged. Negative cases include default-off send, foreign/read-only and forged/replayed IDs, owner/device revoke/expiry, wrong signature/challenge and TLS wrong CA/SAN/expired leaf. Capture of actual widget-to-wire round trip separately passed; screenshot not included in repository. Actual fixture runtime directory empty after disposal. The 320dp / 150% RU dark UI tests verify explicit uncertain status instead of auto-resend and background state disposal; ordinary app has no lab entry.
