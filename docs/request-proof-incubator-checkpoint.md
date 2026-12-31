# Proposed sender-bound request proof: client interoperability checkpoint

This source-only lab mirrors the independently reviewed 1.11 proposed wire
contract. It does not enable any transport, routes, native request signing,
owner enrollment, token persistence, model inference, or application UI.

- Exact domain `Assistessa/Familiar/RequestProof/v1\0`; sorted compact ASCII
  JSON, strict 15 fields, unpadded base64url DER P-256 SHA-256 signature.
- Exact GET session, GET one granted chat messages, POST own session revoke;
  empty body only. Client chat IDs stay within the existing JS-safe integer
  range (narrower than Core's signed-int64 route range). No normalized URI,
  query, fragment, or other request; actual HTTP raw target and duplicate
  header/JSON key rejection remain future transport responsibilities.
- Independent immutable session identity, token hash only, exact TLS leaf
  digest, Core/registry digests, key fingerprint, owner actor, generation,
  session/device, explicit grants, 30-second challenge and session expiry.
  The gate is lab-only, defaults to denial/unavailable, serializes attempts,
  consumes up to 128 distinct local nonces without replay or automatic retry,
  rechecks identity/expiry after each await, discards late results after close
  or rotation. This is not a trusted server replay or authorization boundary.
- The existing native pairing bridge still rejects RequestProof/v1. A distinct
  reviewed native request-purpose signer and actual protected key storage,
  trusted TLS binding and owner provisioning must precede activation.
- No production proof endpoint exists yet. The future Core adapter must enforce
  proof-required sessions without fallback to legacy bearer-only access, actual
  lease and raw target verification, and final scoped publication fencing.

The checked-in vector is public dummy canonicalization data only (expired
synthetic example, no credential/private key), SHA256 of expected payload
`92ac06a3eb4d9d3203f4c6bd660037d837843d1c608baf39032b616da30c59bb`.
Tests use existing ephemeral test-only PointyCastle P-256, with optional
independent Python cryptography verification by explicitly setting
`FAMILIAR_REQUEST_PROOF_PYTHON` to an installed interpreter with cryptography.
No Core source is included. This does not constitute real Core transport,
native hardware signing, or production-ready authorization.
