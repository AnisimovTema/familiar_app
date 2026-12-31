# Core v0.4 owner-device pairing client — isolated TLS fixture checkpoint

This is a separate **native Dart lab transport**, not production pairing/login,
not an app connection toggle and not a live Core service. Familiar's demo UI,
PIN and existing v0.1/v0.2 fixture adapters remain unchanged. No HTTP fallback,
legacy/global access, actions or production endpoint/credentials. The new
transport exposes read-only chat/history and capability discovery; it does not
submit text turns or merge history/SSE.

## Contract and key boundary

Verified Core source contract Familiar-Core-Mobile-Pairing-Contract-v0.4.md,
SHA256 f2698a7574197b1ae541484e6e0344f95c7373e5f40ff192e077caed932e682b.
Public offline test vector test/fixtures/mobile_pairing_v0.4.json copied
from Familiar-Core-Mobile-Pairing-Fixtures-v0.4.json, source SHA256
a05339b849afe7e1e22dc7406ec18c18b0fd49e93ffd39f946bc9ca86b17af91
(worktree bytes; Git may normalize line endings).

- Owner-lab envelope includes explicit expected numeric loopback origin/public
  fixture CA digest, exact device ID, generation, expiry, asm2e_ challenge,
  original payload bytes, public key SHA256 fingerprint, exact approved chat/
  converse IDs and Core binding digest. This is not a trusted production owner
  bridge or proof of human consent. Validate identity, expiry (300s TTL with
  10s local skew allowance), canonical token/JSON, digest and scope binding.
  JSON canonical comparison rejects ambiguity, duplicate/extra fields; sign
  **original bytes verbatim**, never reconstructed or trimmed bytes.
- DeviceKeySigner exposes only public SPKI DER and P-256 ECDSA SHA-256 DER
  signature result. Default is UnavailableDeviceKeySigner, which fails before
  wire. Production native signing and protected bearer storage are unavailable.
  The implementation depends on an approved native signer for canonical DER and
  Core performs full verification; client checks wire bounds and public-key
  fingerprint, not a bespoke ECDSA implementation.
- Established PointyCastle 4.0.0 + ASN1lib 1.6.5 are **dev-only**, resolved
  offline from cache. Ephemeral software key generated in test memory via
  standard library key generator/ECDSA; no private key export, no fixed secret
  or production software signer. Verified public Core vector signature with
  exact payload, modified payload and modified signature rejected.
- POST /v1/mobile/session/exchange: Authorization Bearer asm2e_<43> and exactly
  one X-Assistessa-Pairing-Proof, unpadded base64url of DER (<=72 bytes / <=96
  chars). Empty body and no query. Only asm2s_<43> canonical session bearer
  accepted; actor owner-local, chat.read scope, matching opaque device/session
  IDs, 900s TTL with 10s local skew allowance. Generation tracked locally
  from the approved envelope because server session response does not return it.
- Never auto-replay exchange, even on TLS/network timeout/401: local generation
  watermark advances before wire attempt. Higher-generation local envelope
  invalidates old authority before signing; stale in-flight response cannot
  publish. Key mismatch, invalid local envelope and default deny occur pre-wire.
  401/revoke/expiry/protocol errors clear bearer and session. Actual owner
  revoke/expiry verified; actual successful generation-2 cross-wire rotation
  was NOT exercised; local guard tested with unregistered generation-2 fixture
  and unavailable signer (no generation-2 proof sent). No refresh.

## TLS and scoped read boundary

Only HTTPS numeric 127.0.0.1 or ::1 explicit port, no credentials/path/query/
fragment/proxy. Private dart:io IOClient, SecurityContext(withTrustedRoots:
false), explicit approved public CA bytes verified against their SHA256,
minimum TLS1.2, reference identity and certificate chain validation. No
badCertificateCallback and no redirect/downgrade. No injectable insecure HTTP
client. Bounded timeout and response size, abortable requests, sanitized typed
errors and Retry-After, no automatic retries.

GET /session, /chats, /chats/{id}/messages exact known scoped chat and fields;
GET /chats/{id}/conversation capability only, exact chat.read/converse set,
mock boolean and actions_allowed=false; no send method. Per-session approved
read/converse IDs can narrow, never silently expand. Current list must include
chat before reading; foreign/absent ids indistinguishable and not queried.
Strict same-chat message IDs in ascending order/exclusive cursor. Explicit
self-revoke locally clears immediately and aborts in-flight reads. No cache:
future UI must drop already-returned data on invalidations.

## Actual independent Core HTTPS fixture verification

Opt-in native test file test/mobile_pairing_core_https_test.dart launches the
separately reviewed Python fixture source through private Process.start pipes,
sends **only public ephemeral SPKI**, receives synthetic bootstrap in memory,
does not log/print/persist its challenge, payload or bearer, and requires stop/
disposed ack + exit zero. The test verifies the explicitly provided fixture
source SHA before launch. The Windows Dart inherited stdin pipe refused
os.set_blocking(False) (ACCESS_DENIED); Core worker fixed its bounded fixture
reader using PeekNamedPipe availability and exact bounded read, while stdout
remains standard nonblocking. This was fixture IPC compatibility, not a change
to TLS/authorization. Verified source hash used:
f569220ac8741b8a95f08be6a9921976efbf9dcc6f374b5db734f4eb9c86458e.

Run only against the isolated approved lab and interpreter:

    $env:FAMILIAR_CORE_TLS_PYTHON='<authorized test Python executable>'
    $env:FAMILIAR_CORE_TLS_HARNESS='<isolated core/tests/mobile_tls_harness.py>'
    $env:FAMILIAR_CORE_TLS_HARNESS_SHA256='f569220ac8741b8a95f08be6a9921976efbf9dcc6f374b5db734f4eb9c86458e'
    fvm flutter test --no-pub test/mobile_pairing_proof_test.dart test/mobile_pairing_core_https_test.dart

Without these explicit inputs actual integration tests are skipped, offline
proof tests always run. Full actual 9/9 HTTPS cases passed: exact proof and
scoped read/capability/self revoke; unknown challenge/wrong signature/no replay;
owner revoke and owner expiry; local expiry during read; wrong CA followed by
successful correct CA proving challenge did not reach HTTP handler; trusted CA
with wrong SAN rejected; expired leaf rejected; local higher-generation
invalidation before signer. Every fixture stopped/disposed with exit0 and
runtime directory empty. No public socket, no real user data, no model/GPU.

## Remaining production gates

Real owner authenticated enrollment/out-of-band identity and fingerprint
verification, OS P-256 key hardware/nonexportable native binding, Keychain/
Keystore/DPAPI protected storage, physical device proof and biometric unlock,
secure route and CA distribution/rotation, trusted time, durable owner/device/
chat identity and ACL lifecycle, audit/retention, sender-constrained sessions
and separate immutable signed-plan authorization for actions. A local PIN is
not owner permission. Actual phone/Windows remote integration, live listener,
model text execution, guest or approval/action wiring not added.
Later isolated v0.5 mock text and app controls: see [paired chat Incubator checkpoint](paired-chat-incubator-checkpoint.md). The default paired transport remains read-only.
