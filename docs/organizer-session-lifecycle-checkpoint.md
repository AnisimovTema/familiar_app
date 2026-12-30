# Organizer fixture UI session lifecycle — focused hardening

Based only on frozen PR #4 `082ebdbb10df333a5f2a6f8da2c21f94d4142714`. No dependency on PR #5, no grant/API/wire changes or new dependency. Default app remains demo, real owner activation remains disabled.

## Reproduced gap

The disposable combined-PR review tree exposed a fixture-only lifetime gap: externally injected `OrganizerReadBloc` survived route disposal/PIN background lock, retained its lists/details, and a fresh app session after sign-out could reopen the same synthetic provider. The route itself was hidden while locked. This is not evidence of present real user-data access; it is a pre-production session isolation issue.

## Correction

- Bind an injected organizer view to one app session identity. This is only an additional UI fence, never Core owner proof or a grant. Missing identity or different new app session permanently denies the old provider; a new independently verified provider is necessary.
- Read route disposal clears visible collections, details, owner filters, scope stamp and pending response authority; epoch advancement invalidates late replies. A bound provider cannot refresh while its route is closed. Same still-authorized session can explicitly reopen and reload under a fresh Core scope stamp. Core revoke still independently clears data and cannot be bypassed by reopening in the same app session.
- Default demo and explicit standalone synthetic fixture tests remain unchanged. No writes or production connection. Four new tests cover real profile route back/PIN lock/sign-out/new demo session, explicit same-session reopen, stale lists/details/children and independent scope revoke.

## Verification

Linux Flutter 3.47.5 pinned dependencies, `flutter analyze --no-pub`, full offline suite. Previous exact independent HTTPS proofs were v0.11 organizer 2/2 on `e6dc46e` and v0.12 ownership 2/2 plus v0.11 2/2 on `082ebdb`; no transport code changed here. Old pinned cloud harness enables Uvicorn Runtime lifespan, so **not rerun on this UI-only branch**; do not claim new actual HTTPS tests. Android compile pending desktop availability (no SDK in cloud); iOS unbuilt/physical untested. Review-only; owner merges/activates separately.
