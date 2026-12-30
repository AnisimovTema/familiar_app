# Core / Familiar exact-plan v0.6 (offline authorization-contract lab)

The authorized Core contract and public-only vector were materialized from
Library and their SHA256/length verified before implementation:

- Familiar-Core-Exact-Plan-Contract-v0.6.md: 9933 bytes,
  dd06c415fc2876c6508c1d2dde9cc10aec5ba3909a2d17f1fb177d27da632729.
- test/fixtures/mobile_exact_plan_v0.6.json: original 2509 bytes,
  1f4bdbfd95223516ee0e05921f28e807cf688566897ac2c5241c919368c38abe.
  Git may normalize line endings; JSON and its embedded canonical byte
  encodings are preserved. No private key, owner secret, bearer or usable
  challenge added. Static sample is expired.

## Exact bytes and scope

The parser verifies strict canonical unpadded Base64URL, ASCII JSON
(sort_keys, compact separators, ensure_ascii=True) and SHA256 of exact
plan and payload. The flat string/int encoding is reconstructed only
for equality checks and *synthetic fixture construction*: duplicate,
unknown, missing, reordered or alternatively encoded keys, whitespace,
nonintegral numbers, unsafe integers and invalid Unicode/printability
fail closed. UTF-16 surrogate pair escapes are lowercase; no normalizing
text. Client accepts only cross-platform safe positive integers <=2^53-1
rather than rounding a 64-bit Core ID; larger Core IDs fail safe until
a dedicated lossless transport contract exists.

Exact Plan operation is fixture.record only, synthetic target
fixture_... and printable bounded value. Independent expected fixture
context must include distinct read and action grants, actor, device,
generation, exact chat, session, grant epoch, Core binding digest, key
fingerprint, plan ID and revision. Challenge outer identity/expiration,
plan digest and all exact signing payload fields are compared; deadline
is not later than session expiry or now+90 seconds. Signing domain is
Assistessa/Familiar/ExactPlan/v1 followed by NUL, never Pairing/v1.
Original raw bytes are immutable copies; no signing API is enabled.

Existing dev-only PointyCastle / ASN1lib public fixture verifier checks
the true Core ECDSA P-256 SHA-256 DER signature on original bytes, wrong
key, tamper, invalid/noncanonical DER/base64. Historical synthetic
clock permits structural fixture verification; actual wall clock
rejects expired sample. Native pairing signer explicitly rejects the
ExactPlan domain before caller authorization/platform invocation;
its platform gate and app PIN remain unchanged. No runtime software
signer or crypto fallback.

## Exact review, local choice only

Separate chat header entry opens a synthetic frozen plan, displays exact
operation, target, unmodified value, revision/ID, all bound context fields,
plan and payload digests, and canonical ASCII plan. It uses deterministic
fixture chat position, not a real Core chat ID. Explicit approve/reject
records only a local demo selection; no signature, owner authentication,
Core permission, HTTP call, action, execution receipt or side effects.
Previous demo-message proposal UI remains distinct.

Route-local review BLoC and session-local lab ledger validate exact visible
challenge and digests, prevent replay and changed challenge for same
revision/session/grant, stale revision, observed expiry and wall-clock
rollback. Expired, altered, abandoned or already selected challenges
cannot be reused. PIN lock closes review; sign-out resets synthetic ledger.
Voice demo stops on review overlay. No actual Core action API or real owner
bridge introduced. Real production owner consent, native action-only key
presence and signer, grant transport/verified scope, trusted time and receipt
reconciliation remain separate gates; neither a local selection, app PIN,
device proof, existing chat.read nor chat.converse authorizes an action.

Tests verify exact public cross-language vector, non-ASCII and supplementary
Unicode canonical bytes without normalization, bad shape/digests/signature,
foreign/mismatched scopes/epoch/revision/expiry/replay, explicit local
review choices and terminal states, narrow Russian/English and dark tablet,
lock/signout and prior proposal compatibility. Android build only;
native iOS and real device/owner presence unverified. No new dependencies.
