# 1.11 proof-bound HTTPS interoperability (private synthetic fixture only)

This client is separate from the existing v4 bearer-only chat mock. No app
entrypoint, production origin, owner authorization, native signer or token
persistence is enabled. Explicit fixture configuration and a fresh test-only
P-256 signer are required. No fallback to old routes, no chat list, send,
pagination, actions, projects, file/memory access or real account data.

The actual Core isolated proof-bound ASGI API was verified through a dedicated
private HTTPS listener, original exact enrollment and sender-proof seams and
synthetic SQLite history. No Runtime/scheduler/model started. Its private source
is not part of this repository. Frozen private fixture source SHA256:
`45f3a8537199e048777ccb79ee071a3028a6cfc16e9dcab8cedea9ab6d46afe1`.
Exact approved Core API source hash:
`0c34c69882b0ef25ecca144f6ef0c25b8baf6303d44d6d231a7cdbeac8b0c7f5`.

The test fixture communicates via private stdin/stdout pipes only, generates
ephemeral owner-enrollment and TLS data, uses an independently held synthetic
P-256 key, and exits/cleans all files after each scenario. No output credentials
or private key files are copied to the repository. Opt in using absolute
`FAMILIAR_PROOF_TLS_PYTHON`, `FAMILIAR_PROOF_TLS_HARNESS`, and exact
`FAMILIAR_PROOF_TLS_HARNESS_SHA256`, then run
`fvm flutter test --no-pub test/request_proof_https_test.dart`.
No auto-download or external service.

Transport constraints:
- Numeric direct IPv4 loopback HTTPS only; independent fixture CA bytes and
  digest, TLS >=1.2, normal chain/IP SAN validation. Standard Dart
  SecureSocket connection factory verifies peer certificate DER hash **before**
  handing any socket to HttpClient, hence before any bearer/Authorization
  header can leave. No trust bypass, redirects, proxy or legacy fallback.
- Exact challenge POST (empty body, exact intended method/path headers), then
  one canonical proof-signed request, no blind retries. Independent volatile
  bearer hash, device/session/generation, Core/registry/leaf binding, grant,
  30-second challenge and 900-second session expiry; close clears bearer and
  fences pending signer/transport. Read responses bounded to 262144 bytes,
  exact compact JSON and fields, exact personal chat and ordered message IDs.
  History is a snapshot with no inferred recipient receipt.
- Only verified own session, exact authorized personal history and own revoke.
  Foreign chat locally blocked; even incorrect injected local grant is denied
  by Core. Server independently refuses replay and revoked bearer/grant.
  Actual TLS grant revoked after signing but before signed target returns no
  history; the distinct Core consume-to-publication race was verified by its
  prior isolated ASGI tests, not induced by this Dart TLS test.
- Unrelated CA, incorrect IP SAN, expired leaf and valid-chain wrong leaf pin
  each must cause zero observed server HTTP requests/zero signer calls.

Production still requires actual independent owner approval/provisioning,
trusted CA/leaf distribution and authority lifecycle, separate native
request-purpose signer and protected device key, protected session workflow,
physical Android/iOS verification and real Core service composition. No claim
of a live Assistessa connection. Existing v4 and native hardware gates unchanged.
