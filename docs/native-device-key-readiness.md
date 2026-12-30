# Native pairing key readiness (not enabled)

Familiar still opens its demo UI; no device pairing UI, native key generation,
live Core connection, or bearer persistence is activated. Both Android and iOS
native source gates are hard-coded **false**, separate from the Dart consent
callback. No settings flag, route, app PIN, platform switch, or remote request
can open the gate. The default v0.4 signer remains UnavailableDeviceKeySigner.
This is preparation for a separately reviewed, explicitly authorized physical
lab, not a production security claim.

## Narrow channel contract

Channel: tech.restoreinternet.familiar/pairing_key_v1. Client-side creation and
binding are separate; a signer never creates, replaces or deletes a key
implicitly. The caller must allocate a fresh high-entropy 128-bit alias
(familiar.pairing.v1. followed by 32 lowercase hex digits) and keep its approved
public fingerprint independently. Alias generation and durable owner identity
are not implemented here.

- create: alias only; explicit caller approval and OS biometric authorization.
- publicKey: alias and expected_fingerprint (SHA-256 of canonical 91-byte P-256
  SPKI DER); exact identity check, no key creation. Public bytes only.
- sign: alias, expected_fingerprint and exact pairing payload bytes (domain
  Assistessa/Familiar/Pairing/v1 followed by NUL, maximum 2048 bytes). Dart
  authorizer receives the operation, alias, fingerprint and payload digest,
  never a password or bearer; native cryptographic authorization remains
  independent. Returns same alias/public SPKI and canonical ECDSA SHA-256 DER.
- delete: exact alias/fingerprint; explicit consent plus native biometrics.
  No replacement or bulk removal. Local deletion is not Core session revoke.
- Responses accept exact fields and types; unknown/extra fields (including an
  attempted private key field), wrong alias/key, malformed SPKI/signature,
  invalid/cancelled/unavailable/missing/invalidated/duplicate and busy are
  rejected. Errors are sanitized; no fallback, automatic reattempt, or raw
  platform error data. Fixture test keys exist only in test memory. The bridge
  checks wire structure; cryptographic verification is Core's responsibility.

An affirmative callback is not proof of owner identity or OS authentication.
Future app UI must require user-confirmed PIN setup before offering biometrics,
plus an independent owner-approved operation and a current OS biometric
challenge. Device PIN/passcode only enables prerequisites here; it does not
replace strong biometric key authorization. No real app session or token is
persisted. Explicit deletion needs independent owner confirmation/revocation
and fresh alias after invalidation; no alias reuse or silent recovery.

## Android (API 30+ controlled source)

AndroidKeyStore EC secp256r1, signing only SHA256withECDSA; key creation sets
SHA-256 only, authentication per use, BIOMETRIC_STRONG and invalidation on
new enrollment. KeyInfo required to confirm size, purpose, digest, secure
hardware and hardware-enforced user authentication; software-only or unsupported
device fails closed, no fallbacks to standard software KeyPairGenerator.
Public key is certificate X.509 SPKI; sign uses the exact Signature
CryptoObject from the biometric prompt callback. Create/delete require a
separate explicit biometric prompt; public key lookup is a foreground
authorized read. Cancel/error/activity cleanup discards operation. No private
key bytes returned, no logging. Android debug APK compilation verified on
Windows; physical TEE/StrongBox, prompt and lifecycle behavior not verified.
No StrongBox claim: secure hardware may be TEE.

Primary references:
- https://developer.android.com/privacy-and-security/keystore
- https://developer.android.com/reference/android/security/keystore/KeyGenParameterSpec.Builder
- https://developer.android.com/reference/android/hardware/biometrics/BiometricPrompt.CryptoObject
- https://developer.android.com/identity/sign-in/biometric-auth

## iOS (source inspection only)

Security SecKeyCreateRandomKey with kSecAttrTokenIDSecureEnclave, P-256,
permanent device-only keychain item with passcode-set accessibility,
privateKeyUsage and biometryCurrentSet. No non-Enclave fallback. Fresh
LAContext biometrics-only authorization for each explicit operation; no
passcode fallback in this pathway. SecKeyCopyPublicKey and public-only
SecKeyCopyExternalRepresentation produce ANSI X9.63 point; fixed standard
SPKI header for id-ecPublicKey/prime256v1, no EC arithmetic. Sign exact
message with ecdsaSignatureMessageX962SHA256, not prehashed input; preserve
DER result. Lookup rejects ambiguous duplicate key tags; deletion uses the
exact key application label plus scoped tag/type/class. Public key digest
must match caller's approved fingerprint. Face ID purpose description
provided. OS-native API and Secure Enclave behavior, Keychain attributes,
prompt background/cancel/biometric enrollment invalidation, no-export guarantee,
and actual source compilation are **not verified** (Mac offline). Do not
enable this gate until build and physical tests pass.

Primary references:
- https://developer.apple.com/documentation/security/protecting-keys-with-the-secure-enclave
- https://developer.apple.com/documentation/security/secaccesscontrolcreateflags/biometrycurrentset
- https://developer.apple.com/documentation/security/seckeycopyexternalrepresentation(_:_:)
- https://developer.apple.com/documentation/security/storing-keys-in-the-keychain

## Required test gate before any real pairing

Review both native implementations; compile iOS on Xcode. Use a distinct
authorized debug-lab build, temporary fresh synthetic alias, isolated test
device with owner-present enrolled biometrics and OS passcode, no live
credentials/core/personal data. Only then enable the native lab gate in that
build (never the default/release build), independently authorize each action,
exercise create/retrieve same fingerprint, sign and verify public test proof,
deny/cancel/retry explicit only, app background/lock, invalidation on biometric
enrollment change, wrong fingerprint, duplicate alias, precise deletion,
prove no private export and no silent software fallback. Ensure background or
locked-state invalidation and native cancellation are robust on each platform
before connecting to a future owner-approved Core endpoint. User must personally
accept biometric prompts; do not generate or delete any key without that
separate approved physical test. Verify Core session revoke independently.
Owner out-of-band enrollment/identity, secure token persistence, production TLS
and durable grants are separate gates, not this milestone.

## Future iPhone 11 physical smoke (separate authorization)

When the Mac is available, check installed iOS compatibility with its Xcode
toolchain and the app deployment target. For the owner's device use Xcode's
Personal Team (Apple Account signed into Xcode, automatic development signing,
unique lab bundle ID if needed, provisioning expires periodically). No
TestFlight is required for a personal on-device development build. Paid team
is needed for distribution and some capabilities; do not assume hardware or
signing readiness before checking.

First test Face ID successful/cancel/unavailable/lockout and changed biometric
enrollment behavior, background/lock, exact synthetic challenge, removal and
no fallback. Later, as a separate milestone after real LAN integration exists,
add a meaningful NSLocalNetworkUsageDescription and verify allow/deny and
revoked permission on the iPhone. The simulator does not implement Local
Network privacy; its success is not a physical LAN-privacy test. There is no
LAN request or Local Network purpose string in this pairing lab release.

Apple:
- https://developer.apple.com/help/account/basics/about-your-developer-account/
- https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices
- https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy
- https://developer.apple.com/documentation/bundleresources/information-property-list/nslocalnetworkusagedescription
