# Local appearance preference

Profile → Appearance / Оформление can now actually select System, Light or
Dark. It applies the existing reviewed Familiar porcelain/graphite palettes to
the entire demo app; System follows current platform brightness. No palette,
icons, assets or font changes. Existing custom selected controls support touch,
keyboard and selected semantics; vertically stacked on narrow/large text.

This is deliberately a process-local presentation choice, not an account or
server setting. It starts in System for a fresh running app, remains in effect
through PIN lock/sign-out in the same app instance, and resets on app restart.
The UI explicitly says it is not saved. Nothing is written to disk, shared
preferences, native OS settings, diagnostics or Core. A stale/locked/disposed
profile callback cannot select a theme. The root MaterialApp, navigator,
observer, authenticated session, active chat and draft are retained across
appearance changes; no new session or action authority is introduced.

The blocked connection entry has no Profile and keeps System. Storage for a
lasting local preference, real device font/render/haptic behavior and native
build are separate future acceptance. No claim about physical iOS appearance.
