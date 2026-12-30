# Familiar local authentication / lock checkpoint

This release slice is an offline demonstration. It does not connect to Core,
send account credentials, create a device key, or hold a real session token.
The previous Core HTTP adapter remains unwired. Real mobile auth must use the
new scoped server contract and explicit owner authorization, not a legacy
global read/owner credential.

## Implemented and tested

- The app starts behind the authentication gate. Its explicitly labeled
  account form uses Flutter AutofillGroup with username/password hints and
  an obscured password. Empty input is rejected. Password text is retained
  only in its input controller and transient event while verification runs,
  then cleared/disposed. No password is included in BLoC state, logging,
  local files or storage. Dart strings cannot guarantee memory zeroization.
- The gate explicitly requests native finishAutofillContext(shouldSave: true)
  only after the injected authenticator returns a verified owner session and
  the protected-storage seam is available. Failed auth, rejected protection,
  demo entry, and reset verification never save. Group disposal cancels
  autofill. Actual OS password-manager UI still requires device verification.
- Explicit **Enter demo** starts an in-memory synthetic session. Default
  credential sign-in intentionally returns unavailable; never enter real
  credentials. Demo can explicitly skip demo PIN; a verified owner fixture
  cannot. No app content is mounted at the sign-in or lock screen.
- Six-digit app PIN creation and confirmation. A mismatch consumes the draft
  and starts over. The PIN is distinct from system password autofill or SMS
  codes. Auth state contains no PIN, only an opaque draft reference internal
  to BLoC and verification status. The demo uses an ephemeral random HMAC key
  and a volatile verifier; no plaintext PIN or persistent insecure store.
  Five incorrect attempts trigger a 30-second cooldown, including correct
  PIN attempts during cooldown. The UI shows the retry time.
- Manual lock in Profile and automatic lock when the configured app enters
  hidden/paused/detached. Resume does not unlock. Same demo session retains
  chat state without mounting the app's content while locked. Sign-out
  disposes the session-scoped chat state and clears the demo PIN.
- Forgotten PIN requires a fresh, session-bound reauth grant; cancel retains
  the old PIN. Reset disables biometric enablement and returns to mandatory
  PIN setup (demo can explicitly skip). The explicit demo reauth only simulates
  this flow; owner reset cannot use it.
- A demo-only biometric capability seam may be injected by tests. Confirmed
  PIN is a prerequisite for enabling; cancelled verification never enables
  or unlocks; cooldown prevents the synthetic bypass. The shipped
  UnavailableBiometricRepository does not call native hardware, so the app
  does not claim Face ID or Touch ID support.

## Production gates

No permanent PIN is installed in this checkpoint: demo protection is scoped to
the repository's volatile session and disappears on process death. The
PinProtectionRepository interface requires hardened verifier, persistent
platform-protected storage, enforced attempt limits and session-bound reauth
before allowing a real owner session. The default demo implementation
explicitly refuses owner sessions. A protected-storage fixture used by tests
only is not a production implementation.

Actual iOS Keychain / Android Keystore storage and token lifecycle, biometric
plugin/device verification, OS password-manager behavior, native privacy
cover/app-switcher snapshots, app background stream suspension, and secure
enrollment against Core's scoped mobile API remain explicit gates. There is
no production login switch or hardcoded admin account. The crypto 3.0.7 package
was resolved from the existing offline cache solely for the volatile demo
verifier.
