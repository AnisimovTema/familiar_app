# Files and built-in editor checkpoint

This milestone adds a synthetic, session-local file browser. The Profile Files tile opens user uploads and Assistessa-owned files as separate scopes. The existing project overview opens only that project's independent demo tree. Names, file bodies and media are intentionally generated samples, not actual uploaded or local files.

- Exact opaque ID and scope lookup; no path translation, fallback or project traversal.
- Breadcrumbs, current-folder search, 20-item initial page and Show more, folders first.
- Plain text, Markdown and code text view/edit with revision checks, explicit save/discard, bounded body size. The existing skill highlighter now lives in shared presentation; code mode also highlights ordinary code outside fences. Text remains editable (cursor, selection and IME preserved), never rendered as HTML or executed.
- Original vector illustration demonstrates preview layout. Video and unknown formats explicitly unavailable; no playback, upload, read, move or delete on a real filesystem.
- Live adapter defaults unavailable. No native file picker, media decoder, external URL, network or filesystem permission. Future integration must use server-issued opaque file IDs and owner-scoped ACL for separate user upload and assistant-owned roots; this synthetic membership is not a trusted security boundary.
- Same-session saved fixtures remain after lock; editor/discard overlays disappear and unsaved content is discarded. Sign-out disposes the fixture repository.
- Android debug build checks compile only; no device or iOS run.
