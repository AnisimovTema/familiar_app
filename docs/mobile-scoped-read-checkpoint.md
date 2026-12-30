# RC8 scoped mobile read-only checkpoint

Fixture-only integration seam, **not an enabled connection**. Familiar's
default login, PIN, Home, and chat are unchanged synthetic demo. No live Core
was contacted. The HTTP repository deliberately accepts only a numeric loopback
HTTP origin, for isolated tests. No production host/configuration toggle,
password login, auth storage implementation, or real enrollment UI. Never
connect the legacy CoreHttpChatRepository using its old global credentials.

Based on Familiar-Core-Mobile-Scoped-Contract-v0.1.md
(SHA256 294cfe13d36fe1e3f83f36302e3426b8b853a0bf5a47b5f4c63be6740f091056)
and unchanged synthetic fixture in test/fixtures/mobile_scoped_v0.1.json
(SHA256 6ae2b4306d6d93cfb3a3411edda4119d32e571ce796c978036706fbf2a764803).
Session verification is GET /v1/mobile/session, not /me.

| Method | Route | Credential |
| --- | --- | --- |
| POST | /v1/mobile/session/exchange | Owner-issued one-time enrollment bearer |
| GET | /v1/mobile/session | Active session bearer |
| GET | /v1/mobile/chats | Active session bearer |
| GET | /v1/mobile/chats/{id}/messages?before&limit | Active session bearer |
| POST | /v1/mobile/session/revoke | Active session bearer |

No body (including no JSON null), token only in Authorization, no redirection
or fallback to legacy API. Exact scope chat.read and actor owner-local; opaque
server-owned device/session IDs. After successful exchange, only active-session
bearer is stored behind MobileSessionBearerStore. Volatile implementation exists
only in tests; no actual secret or real-account claim. No automatic replay of
single-use enrollment or revoke, including after ambiguous timeout. Session
identity and expiry must match on verification; TTL at most 900s plus 10s
clock-skew allowance, expiry checked before/after reads and via local timer.
Server remains the authoritative source of expiry and chat grants.
No refresh; pair again only with new, owner-issued credential.

List only explicit server-granted chats (up to 50). History requests require
membership in the most recently fetched list; exact chat ID in each row,
strict ascending IDs, role/kind/state, exclusive before, 1..100 limit, full-page
cursor is oldest ID. Additional metadata is not accepted. 404 is indistinguishable
for foreign/absent chats. Successful list refresh that removes grants and chat
404 invalidate retained transcript display. 401/403/identity mismatch/protocol
violation clear session locally. Revoke clears the active credential and signals
invalidation before its wire request; if the request fails, owner-side server
revocation may still be necessary. Requests are bounded, abortable, without
automatic retry; typed failure includes sanitized status and bounded Retry-After.
Transport errors do not include raw exception details. Late responses from a
cleared session cannot publish data.

No history cache; previously returned immutable values cannot be erased by the
repository, so any future UI must listen to invalidations, discard all transcript
and selected chats, and never render while invalidated. Demo UI has no access to
this repository. Optional SSE is deferred: it needs separate bounded subscription,
reconnect, snapshots merged by ID, and immediate clearing/cancel on invalidation;
polling is not added as a hidden background feature.

Production blockers remain: Core restricted no-action talk route, trusted owner
pairing, account/ACL lifecycle, safe device key/secure storage, TLS, physical
device and biometric verification, server-side immutable action approval proof,
trusted clock/restart/refresh, auditing and Core security review. No send, approval,
project/resource, global reads or other endpoints exist in this seam.