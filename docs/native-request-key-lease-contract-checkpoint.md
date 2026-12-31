# Native request-key lease contract (private synthetic acceptance)

Existing Android `PairingKeyBridge` uses AndroidKeyStore P-256 + hardware
check and per-use strong biometric CryptoObject; iOS uses Secure Enclave
P-256, permanent private key, `privateKeyUsage`/`biometryCurrentSet` and a
fresh LAContext. Both hard-disabled and both reject non-Pairing/v1 payloads.
Do not expand the existing permanent enrollment key into a request signer.
No platform SDK/compiler or physical device was available for acceptance.

This change is a Dart-only *proposed* method-channel contract, not native
key creation or enrollment, and not a production Core activation protocol.
The channel is unregistered on both platforms; normal app/UI is unchanged.
Without explicit injection/approval, no platform call. Even with the test
approval callback, no actual native handler exists. Mock software P-256
keys are test-only. No new dependency or platform code. No bearer bytes,
private key, generic signing, persistence, native key attestation claim,
production mount or fallback are added.

## Proposed native adapter invariants

An eventual native owner-bound adapter independently creates a distinct,
nonexportable P-256 request key, associates it with the existing permanent
enrollment key and verified local actor/session/generation, obtains exact
one-shot owner approval, and obtains the two purpose-specific lease/PoP
signatures under that owner authority. The existing private Core registry
contract verifies them. Before binding, it needs independently authenticated
Core commit evidence and the exact TLS peer, lease expiration and scope.
The private synthetic fixture's ready pipe is not such production evidence;
no supported production activation receipt/trust transport is implemented.
The native adapter must own that state, not trust a Dart flag or digest echo.

The proposed `request_key_lease_v1` channel accepts only these operations:

| Method | Input | Result |
| --- | --- | --- |
| bindApprovedLease | fresh random operation_id, exact canonical lease_payload and possession_payload, plan_sha256, session_expires_at | same operation_id, matching plan_sha256, P256 public_spki_der, exact expires_at |
| signRequest | operation_id, exact canonical RequestProof/v1 request_payload | same operation_id, exact challenge nonce, ECDSA SHA256 DER signature |
| invalidate | operation_id | same operation_id, invalidated=true only when native local cleanup proven |

Bind must locate the already committed native lease and validate these bytes
against its independent native authority, not activate a proposed lease.
No `create`, `import`, `sign arbitrary`, `activate`, long-lived key alias or
bearer argument. Native checks exact scheme/domain and canonical bytes,
actor/device/session/generation, request key fingerprint, Core/registry/peer
TLS and bearer hashes, scope and both expiries, nonce consumed at most once,
zero body, GET session/history in exact authorized chat IDs or POST own revoke.
No query, path normalization, arbitrary signing or other routes. Native
validates signature key remains hardware protected. No replay on retry.
Before enabling, every request challenge must originate from the native-owned
verified TLS exchange (or independently authenticated Core challenge proof);
Dart-supplied canonical bytes, a matching binding and nonce shape do not prove
that Core minted the challenge. Native tracks its own outstanding authenticated
challenge and exact intended request, and consumes it before signing.
Native monotonic deadline plus independently checked Core wall-clock deadline;
clock rollback must not extend authorization. Max lease 300 s, challenge 30 s,
128 local nonce attempts, timeout/cancel/background/sign-out/lock/engine exit
all deny first then delete key/context. A serialized native operation registry
must tombstone operation IDs, including invalidation racing with bind before
its result arrives. Never allow a late bind/sign to resurrect access; native
startup removes orphaned request keys only in its dedicated namespace. A
failed cleanup remains unconfirmed and unusable, never implies remote revoke.
Dart closes its local authority synchronously and drops late data/signatures;
its timeout or callback cannot itself prove native deletion.

## Physical platform gate (not executed)

Android official [KeyGenParameterSpec.Builder](https://developer.android.com/reference/android/security/keystore/KeyGenParameterSpec.Builder): a positive biometric validity duration is an OS time-window authorization, not operation-bound consent. Existing permanent key remains per-use. A separate bounded request key may use a positively timed, strong-biometric hardware-enforced policy only after the actual provider supports it and physical tests prove scope/expiry, no device credential weakening, no reuse across enrollment changes and no background access. If that cannot be enforced, do not enable. Need Android SDK, debug install on authorized physical hardware, actual hardware key info and failed hardware/software-only case.

iOS official [SecAccessControlCreateFlags](https://developer.apple.com/documentation/security/secaccesscontrolcreateflags): keep existing permanent key biometric policy. Separate Secure Enclave request key must be demonstrably nonexportable and lifecycle-bound; LAContext reuse or recent biometric alone must not be assumed equivalent to an independent short-lived lease. Need compatible Mac/Xcode and physical Secure Enclave Face ID/Touch ID cancellation, enrollment change, lock, background, stale callback and key deletion checks. If native policy cannot enforce the short-lived authorization, fail closed. No SDK installation or terms accepted in this task.

Before enabling either: reviewed native owner authenticated provisioning +
Core lease receipt, native trusted TLS/peer and exclusive proof-required
router, durable owner revoke and immutable chat identity; device-specific
hardware assertions verified by Core; release build gates separate, no Dart
flag override. Explicit native biometric approval for sensitive exact-plan
operations remains separate, never delegated by this read lease.

Acceptance exercises default denial, exact canonical binding, wrong key,
foreign route, pairing-domain substitution, expiry, malformed challenge,
duplicate nonce, late bind/sign, replacement identity, wrong echo, local
cleanup acknowledgement vs false. Actual Flutter Profile -> explicit
approval -> mocked proposed platform contract -> real pinned synthetic
Core HTTPS history -> server revocation -> separate native mock cleanup.
No physical key or production authentication verified.
