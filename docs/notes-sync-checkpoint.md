# Scoped notes synchronization — focused lab

Branch feat/notes-sync, stacked on frozen Foundation c972b2a6e8ae43190aa63e046cb40caead402c4e. Not an enabled production feature. App entry still constructs only the explicit session-local demo adapter; no new connection setting, real owner key, server address, persistent token or personal data.

Core contract v0.10 (RC9-based isolated lab), exact 10610-byte contract SHA256 a65576b9732a048fab7921134ec5abe730f8abb0b6b9408831c05083f9a42bc1; verified local readback. Source contract Library libfile_84f7ff0ad52481919ebcc2f07ac02330.

## Semantics

- Separate async repository with explicit read / write scope stamps, independent of chat grants. Personal scope is null project; fixture project IDs are canonical positive integers representable exactly in Dart. No global access, legacy API fallback or hard-delete.
- Create/update/archive/restore use one high-entropy 32-hex operation ID and expected revision; typed receipt must match exact scope, ID, operation, revision and literal draft. Contract preserves no-op same-revision receipts; changed writes increment by one. An HTTP success alone does not confirm save. Immutable confirmed receipts survive later note revisions on Core.
- Lost/malformed response is unconfirmed. No optimistic success or automatic retry; block conflicting new writes in that scope. Check original GET receipt or deliberately retry the same immutable operation ID; the Core ledger makes replay idempotent. Scope revoke/session expiry disposes cached pages and pending state; late responses cannot restore it. Unconfirmed command is session-volatile; app restart recovery storage is not implemented.
- Core returns literal title/body, no persisted Markdown-format field. Demo can retain its local format; live fixture adapter accepts plain literal text only. Long Core notes beyond the local 120/16000 UI editor bound are readable but not editable, never truncated on save. Archive is reversible and excluded normally, with separate archive filter. Unknown total is not fabricated; pages use bounded offset/has_more, reject duplicate IDs and foreign scope.
- Closed typed notes request vocabulary under /v1/mobile/notes/personal or /v1/mobile/notes/projects/{id}; reuse existing pinned loopback TLS pairing authority with exact body only for POST operations. No arbitrary path/header/bearer, redirects, legacy token, device auth change or external service. Local fixture grant is not human owner proof; server grant remains decisive.
- Read-only scope can view but never submit. Collection denial clears exact scope; mutation 404 conservatively revokes local scope because absence and denial are intentionally indistinguishable. Receipt 404 checks exact read scope but does not infer a result; explicit same-ID recovery remains required.

## Verification

- Core worker verified cross-surface owner/mobile persistence across actual Runtime stop/start on the same synthetic SQLite/database and immutable receipt, plus targeted 23/23. No live Core/owner data read.
- Flutter opt-in actual HTTPS tests use original ephemeral P-256 signer, pinned public fixture CA, private stdio, verified harness SHA c9652731c86203b2080ee4b8b98af9eeaa48a8d270ebecd12d27e56f1df91ece. Both tests verify cleanup on controlled stop. Actual Core commit followed by a deliberately lost returned receipt in client wrapper, explicit GET recovery and same-ID POST replay; no duplicate. Actual scoped list/detail/history, CAS conflict, archive/restore and grant/session revocation. Flutter fixture test does not restart the server; restart is verified independently by the Python Core test. Final exact actual notes 2/2 and previous pairing/TLS 9/9 passed sequentially; no-op mutation same-revision tested.
- Opt in only with exact authorized paths/hashes FAMILIAR_NOTES_TLS_PYTHON, FAMILIAR_NOTES_TLS_HARNESS, FAMILIAR_NOTES_TLS_HARNESS_SHA256; otherwise fixture tests skipped. No bootstrap, bearer, challenge, or private key emitted.

## Remaining checks

No physical Android/iOS device, production server, real token, durable client pending recovery across process restart, background sync or true simultaneous live multi-device editing. Actual owner pairing and secure token storage, app-facing scope mapping/consent and device acceptance remain separate authorization gates. Foundation PR remains frozen; this branch belongs in its own draft stacked PR, owner alone merges.
