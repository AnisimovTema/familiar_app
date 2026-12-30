# Familiar client

Private Flutter client, Android / iOS. Product name Familiar and permanent Android/iOS ID tech.restoreinternet.familiar are approved. No production service, credentials, personal memory, or API key is bundled.

## Architecture
- Feature-first; feature-local domain, data, and presentation layers.
- BLoC coordinates state, repository interfaces separate the UI from transport.
- Material/Cupertino-compatible shell; three icon tabs, Russian/English localization planned; system/light/dark support.
- First vertical slice uses synthetic conversation content. Real API, authentication, approval commands and scope enforcement are not implemented yet.
- Core remains the only source of truth for proposals and confirmations. Do not equate voice identity with authorization or auto-execute draft skills.

## Development
Use FVM Flutter 3.47.5 (locally verified). Run `flutter pub get`, `flutter analyze`, and `flutter test`. Android and iOS runner templates are present. Android debug build requires a configured SDK; iOS build/signing requires macOS and Xcode. Work on feature branches; review/merge through PR.
