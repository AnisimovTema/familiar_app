# RC8 v0.2 scoped conversation fixture checkpoint

Extends the v0.1 scoped mobile read-only client with a separate, opt-in
MobileScopedConversationRepository. App continues to use synthetic demo UI;
no endpoint is wired to it and no live Core or real model was contacted.
MobileScopedHttpRepository accepts numeric loopback fixture HTTP only and
conversation is disabled by default (enableMockConversationFixture=false).
No production configuration toggle, no password/biometric permission, no legacy
fallback and no global reads, tools, actions or approvals.

Verified source contract Familiar-Core-Mobile-Text-Contract-v0.2.md SHA256
160ac15b8fca9c6896ce00c85172759b24e022486b531d0af4457fea4c13e3b3.
Unchanged synthetic fixture test/fixtures/mobile_text_v0.2.json SHA256
6011f2dcdc82c19034ea383cf040b29df7352b0020b6be55601170f5a4006b97
(worktree source bytes; Git may normalize line endings).

- Existing session stays chat.read. Explicit capability discovery is GET
  /v1/mobile/chats/{id}/conversation, requires listed read chat, exact grant
  set chat.read or chat.read+chat.converse, mock=true, actions_allowed=false,
  max_text_chars=3000. Separate opt-in converse required per chat/device.
- prepareTurn registers a 128-bit random client ID and immutable exact text,
  bound to current local session generation plus server device/session IDs;
  no caller-supplied/stale/foreign intent can be attached. Input nonblank,
  at most 3000 Unicode scalars, no NUL or malformed UTF-16, encoded JSON <=16KiB.
- submitTurn POST /.../conversation/turns exactly {client_id,text}, UTF-8,
  correct Content-Type, no query, bearer in Authorization. No implicit tool
  route or action confirmation, even when text contains words such as approve.
- 202 means pending with no reply/error/finished timestamp; 200 means completed
  or failed with exact fields, matching chat/client ID and mock/actions flags.
  Completed reply is plain text, at most 4000 Unicode scalars; failed snapshots
  use typed timeout/transport_failed/invalid_reply/interrupted, no reply.
- pollTurn GET /.../conversation/turns/{client_id} only for a locally known
  pending or uncertain intent, at least one second between contacts. Snapshot
  created timestamp cannot change; terminal results cannot be replayed.
- Never retry automatically. On an uncertain submit (network/timeout/5xx),
  caller can poll or intentionally call recoverUncertainDelivery once with the
  same object and exactly the same bytes. 409/429 and definite errors are not an
  uncertain delivery. A GET 404 cannot distinguish missing turn and missing
  grant: require a fresh chat list and capability discovery before recovery.
  No automatic new ID, refresh or reattachment after session loss.
- 401/expiry/protocol violation clears current session, bearer and local
  capabilities/intent records and signals invalidation; converse_not_granted
  removes only that chat's converse capability and intents, preserving read
  session. Ambiguous 404 clears the chat grant/capability pending rediscovery.
  Revoke clears before wire response, aborts in-flight requests and stale epoch
  responses cannot publish. Future UI must drop already returned content on
  invalidation (repository cannot retract bytes already delivered).
- Bounded request timeout (35s default for mock text, <=40s; read stays 10s),
  abortable request, redirects refused, strictly bounded response, sanitized
  typed status/error codes and Retry-After. At most 1000 volatile local intents;
  no persistence/history merge or SSE. Polling, recovery and send are explicit
  calls, not background work.
- Wire tests use only ephemeral local fake HTTP fixture and MockClient; real
  endpoint, real infrastructure/TLS/biometric/key binding/owner pairing, model
  isolation, retention/audit and physical iOS/Android execution remain unverified.

Real approved text-only inference boundary and server review are still required.
Core v0.2 mock ledger is separate from Core history and SSE; no global action
paths are enabled or inferred. Future production action challenge requires a
distinct server-verified immutable plan, actor/device/chat, fresh proof and
execution gate, not implemented here.