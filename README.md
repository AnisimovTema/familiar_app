# Assistessa client — working name

Private Flutter client, Android / iOS. Product naming and permanent application IDs are pending the owner's decision. No production service, credentials, personal memory, or API key is bundled.

## Architecture
- Feature-first; feature-local domain, data, and presentation layers.
- BLoC coordinates state, repository interfaces separate the UI from transport.
- Material/Cupertino-compatible shell; three icon tabs, Russian/English localization planned; system/light/dark support.
- First vertical slice uses synthetic conversation content. Real API, authentication, approval commands and scope enforcement are not implemented yet.
- Core remains the only source of truth for proposals and confirmations. Do not equate voice identity with authorization or auto-execute draft skills.

## Development
Use FVM Flutter 3.47.5 (locally verified). Run `flutter pub get`, `flutter analyze`, and `flutter test`. Native runners are deliberately pending final product name and bundle IDs. Work on feature branches; review/merge through PR.
