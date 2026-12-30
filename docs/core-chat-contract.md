# Core 0.7.0 HTTP contract checkpoint

The transport adapter was checked against Assistessa 1.10.8 RC7 source:
`core/assistessa/api.py` (chat routes and auth), `core/assistessa/chat_api.py`
(enqueue, list_messages, turn_status), and `core/tests/test_api.py`. RC8 keeps
the same API version; this is not evidence that a running installation was
connected. All tests use synthetic fixtures, including an isolated transient
loopback server. The app still starts with DemoChatRepository.

## Implemented

- POST /v1/chats/{cid}/turns — strict body text, mode=normal, client_id
  (128-bit random hex generated once per submission); 202 response binds
  numeric turn and user/assistant ids. A transient transport failure retries
  that identical payload once, never with a new id. Later manual retries would
  need to persist the same immutable client_id/payload; no live retry UI yet.
- GET /v1/chats/{cid}/turns/{tid} — long poll using client_id, previous,
  after (Unicode code points, matching Python len), wait_ms <= 1000.
  Scope and numeric ids must match the acceptance, and the message state
  must match the turn state. A one-time plausible forward split-read race is
  re-polled without exposing mixed state. A server snapshot replaces the
  optimistic user id with its canonical id, and assistant snapshots replace
  text by stable id rather than appending. Complete, partial, failed and
  interrupted are terminal; queued and running are not.
- GET /v1/chats/{cid}/messages?before&limit — ascending scoped messages,
  exclusive numeric cursor and max 100. A full page supplies its oldest id
  as nextBefore; an empty/short page ends pagination. History transport is
  available, but not connected to the UI.
- Bounded per-request and overall turn deadline, abortable HTTP requests,
  bounded response body, redirect refusal, typed sanitized failures,
  one identical retry for network/timeout and selected transient 5xx.
  401/403/409/429 propagate without automatic retry; Retry-After is retained.
- package:http 1.6.0 was resolved offline from the existing package cache;
  product adapter is cross-platform. A loopback-only fake server test is
  native Dart test code.

## Security / remaining gates

The constructor pins one explicit numeric chat id to an approved HTTPS origin.
Insecure loopback requires an explicitly enabled test-only flag. Auth is
obtained through CoreOwnerTokenProvider and goes only in Authorization.
No default origin, actual token, secure-storage implementation, global chat
read, guest credential path, action command, or production switch exists.
The adapter accepts only ordinary normal text turns; Core itself may act on
some normal text, so production wiring still needs explicit owner scope and
server-side authorization/confirmation review. This client scope is not a
substitute for Core ACLs. The decide method rejects without HTTP, and real
handoff/proposal metadata is not interpreted as authorization. Persisted
idempotency/reconnection, iOS Keychain/Android Keystore login, actual Core
integration, history UI, and physical-device tests remain future gates.
