# Familiar client

Private Flutter client, Android / iOS. Product name Familiar and permanent Android/iOS ID tech.restoreinternet.familiar are approved. No production service, credentials, personal memory, or API key is bundled.

## Architecture
- Feature-first; feature-local domain, data, and presentation layers.
- BLoC coordinates state, repository interfaces separate the UI from transport.
- Material/Cupertino-compatible shell; three icon tabs, Russian/English localization planned; system/light/dark support.
- Synthetic chat slice includes explicit **Demo action** preview, separate Approve/Reject controls, an in-memory receipt, and safe same-decision retry. Scope is checked against the exact chat, turn and proposal; no real actions execute. The isolated Core 0.7.0 HTTP transport is implemented and fixture-tested; authentication, server authorization, durable idempotency, and device biometrics are not implemented; non-demo proposals cannot be decided through this slice.
- The three icon-only navigation destinations have semantic labels, haptic selection and reduced-motion/high-contrast handling. `GlassNavigation` is a replaceable, dependency-free frosted-glass fallback, not native Liquid Glass.
- See [the Core HTTP contract checkpoint](docs/core-chat-contract.md). The default app remains demo-only; no live switch or production endpoint is configured.
- The [local authentication and lock checkpoint](docs/local-auth-checkpoint.md) adds an explicit demo entry, native autofill hints, six-digit demo PIN/confirmation, rate limit, lock/reset flow, and biometric prerequisites. Real credentials, persistent protected storage, native biometrics and Core login remain disconnected.
- The [Home feed and quick widget checkpoint](docs/home-feed-checkpoint.md) implements grouped synthetic entries, paginated history, configurable preview widgets and context navigation. No actual tasks, timer, reminder or weather operation executes.
- Core remains the only source of truth for proposals and confirmations. Do not equate voice identity with authorization or auto-execute draft skills.

## Development
Use FVM Flutter 3.47.5 (locally verified). Run `flutter pub get`, `flutter analyze`, and `flutter test`. Android and iOS runner templates are present. Android debug build requires a configured SDK; iOS build/signing requires macOS and Xcode. Work on feature branches; review/merge through PR.

## Artwork credits
[Core Line icons by Streamline](https://www.streamlinehq.com), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See [third-party artwork notices](THIRD_PARTY_NOTICES.md).
