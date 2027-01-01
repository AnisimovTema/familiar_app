# Android build flavors and signing readiness (source-only)

The approved package identities remain `tech.restoreinternet.familiar.demo`,
`tech.restoreinternet.familiar.preprod`, and `tech.restoreinternet.familiar`
for production. The Flutter flavor/define agreement remains unchanged.

| Flavor | Debug / profile | Release mode |
| --- | --- | --- |
| demo | Existing development signing, offline demo entry | Local development-signed `.demo` demo, unchanged release-mode test workflow |
| preprod | Existing development signing; real connection blocked | Local development-signed `.preprod`, real connection blocked |
| prod | Existing development build only, real connection blocked | **Unavailable**: AGP does not create the variant until a reviewed production signing configuration is provided |

`demo` and `preprod` retain the existing debug signing config in their distinct
flavors; it is no longer the global release build-type signing identity.
`prodRelease` is explicitly disabled, not silently unsigned/relabelled or
signed by debug keys. Existing prod debug/profile builds are development-only,
not distribution; use demo/preprod for ordinary local testing so the future
permanent app ID does not collide. No signing key, password, certificate,
keystore file, network endpoint, or owner credentials are added or read.

The preprod/prod manifests declare only INTERNET for later normal HTTPS use;
no network security config or cleartext/trust exceptions, background access,
authentication, or production endpoints are enabled. Existing debug/profile
INTERNET for Flutter development tooling stays unchanged. No INTERNET added
in main/demo release source. The actual merged permissions (including any
transitive library manifests) still require native verification.

Existing Flutter workflow, after a compatible SDK is available:

```sh
flutter run --flavor demo --dart-define=FAMILIAR_FLAVOR=demo
flutter build apk --release --flavor demo --dart-define=FAMILIAR_FLAVOR=demo
flutter build apk --release --flavor preprod \
  --dart-define=FAMILIAR_FLAVOR=preprod \
  --dart-define=FAMILIAR_CORE_ORIGIN=https://example.invalid \
  --dart-define=FAMILIAR_CORE_PROTOCOL=mobile-native-proof-v1
```

The reserved example origin is only a build-configuration example, not a
server and never an authenticated host. Both valid preprod/prod entries
remain visibly blocked. No user should attempt real pairing from this build.

Before enabling `prodRelease`, owner chooses legitimate Android release/upload
signing identity and configures it locally or in a properly approved CI secret
store (official Flutter Android deployment instructions). Never commit private
key material, passwords or key.properties; the repo already excludes the
usual *.keystore and key.properties. Review exact secure config, validate
expected public signing-certificate fingerprint and distinguish the debug
identity before re-enabling the variant. A missing or invalid explicit release
identity must fail; no fallback to debug. Configure store app signing separately
if publishing. Do not remove the variant guard merely to make a local APK.

Physical/native gate: actual AGP9.1/Gradle9.3.1/Flutter3.47.5 compile, inspect
variant tasks (prodRelease absent; demo/preprod release present), actual APK/AAB
merged manifests and application IDs, verify signer fingerprints using official
Android tooling; confirm demo/preprod debug/profile still usable. No SDK/tool or
native device was used here; this is source readiness only. Existing native
key lifecycle, trusted Core identity, protected protocol, iOS build/privacy,
and real application acceptance remain separate HOLDs.

Primary references: https://developer.android.com/reference/tools/gradle-api/9.1/com/android/build/api/variant/AndroidComponentsExtension ; https://developer.android.com/reference/tools/gradle-api/9.1/com/android/build/api/variant/VariantSelector ; https://developer.android.com/reference/tools/gradle-api/9.1/com/android/build/api/variant/VariantBuilder ; https://developer.android.com/build/build-variants ; https://docs.flutter.dev/deployment/android
