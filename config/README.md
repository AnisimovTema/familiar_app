# Familiar build environments

Flutter 3.47.5. Config values are **public, non-secret build metadata**.
Do not place tokens, credentials, signing keys, real user data, or sensitive
parameters in any .env or dart-define. The build validator allows exactly
the three documented keys and prints no values. No runtime .env is loaded.

- demo: offline UI and synthetic/demo data only.
- preprod: explicit Laboratory target; separate app ID suffix .preprod.
- prod: explicit Assistessa target; original app ID tech.restoreinternet.familiar.

For compatibility, the old unflavored build with no defines is offline demo.
A conflicting native and declared flavor, or missing explicit preprod/prod
define, is blocked. A valid preprod/prod HTTPS origin and protocol still do
not establish a connection: the reviewed real scoped native/host bridge is
not implemented. No Demo repository, auth, chat or automatic fallback starts.

The target protocol label mobile-native-proof-v1 is a configuration marker,
not a claim that the deployed Core supports it. For both actual targets,
copy config/preprod.env.example or config/prod.env.example to the matching
local .env and set the approved HTTPS origin (root origin only, no path or
credentials). Keep local env files out of git.

On Mac, with your own Xcode signing and installed Flutter 3.47.5:

    dart run tool/validate_build_config.dart config/demo.env
    flutter run --flavor demo --dart-define-from-file=config/demo.env
    flutter build ios --flavor demo --dart-define-from-file=config/demo.env

For preprod or prod, replace both occurrences of demo in each command with
the matching flavor. Currently those builds intentionally show a blocked
connection screen. For Android use flutter build apk with matching flags.
Web/Windows can use --dart-define-from-file without native --flavor.

Native flavors are source configuration; iOS build/signing requires macOS
and actual device verification; this Linux check does not claim that result.
Existing legacy Runner scheme remains for offline compatibility. Android's
previous debug-signing placeholder is unchanged; do not distribute a
production-signed build until real signing and transport are configured.

The shared effective iOS Runner Info.plist contains the local-network
purpose description for direct access to an explicitly configured server.
This declares the purpose only; it does not grant permission, enable
discovery, weaken ATS, or trigger a request in the offline/blocked UI.
No Bonjour service is declared. Once the approved native transport exists,
check the real iPhone local-network permission prompt and denial/retry
on the device.
