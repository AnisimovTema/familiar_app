# Private delegated request-key lease client review

This extends the prior private PR30 HTTPS fixture client only. No UI, actual
owner provisioning, native signing or application connection is enabled; no
production credentials, server source or key material are included. Existing
native Pairing/v1 methods and hardware gates are unchanged. The long-lived
enrollment key and separate short-lived request key are distinct; actual
fixture uses ephemeral software P-256 through a mock OS signer interface,
not AndroidKeyStore or Secure Enclave.

The canonical public dummy lease vector has separate
`Assistessa/Familiar/RequestKeyLease/v1\0` and
`Assistessa/Familiar/RequestKeyPossession/v1\0` purpose domains. Strict exact
canonical ASCII JSON, fields/types/digests, ordered explicit scope, key
fingerprints and independent binding, distinct original session expiry and
shorter request-key authorization expiry. Native owner approval and protected
key lifecycle remain prerequisites, not satisfied by parsing or a client
Boolean. Existing approved session response is checked against original
session expiry; local returned descriptor, timer, challenge and late
signature checks use earlier authorization expiry.

Private delegated fixture exact source SHA256
`6cbf79b6b574028d232f4e26042fb7523e0794f6f55e677b4cbb61e0c146c971`.
Opt in with `FAMILIAR_PROOF_TLS_PYTHON`,
`FAMILIAR_DELEGATED_TLS_HARNESS`, and
`FAMILIAR_DELEGATED_TLS_HARNESS_SHA256`, then
`fvm flutter test --no-pub test/request_key_lease_codec_test.dart test/request_proof_https_test.dart`.
No auto-download, no external listener. Exact fixture uses private pipe
two-key public SPKI, authentic enrollment signature, separate lease approval
and possession signatures, exact actual delegated Core HTTPS challenge and
request. The fixture pipe is authorized synthetic trust, not a production
authority. Existing enrolled-key actual fixture can independently be enabled
using its unchanged environment variables.

Actual production still requires trusted independent native owner and
transport binding, nonexportable key lifecycle, durable scoped revocation
and lock ordering, exclusive proof-required router with no bearer/enrolled
fallback, stable immutable chat generation or retirement of grants before
ID reuse, and native SQLite handle/ACL authority. Owner revocation must
actually revoke lease/session/device, not merely change an authorizer
Boolean. No actual physical device, production owner, live Assistessa or
real data. No claim Android/iOS builds or hardware signing verified.
