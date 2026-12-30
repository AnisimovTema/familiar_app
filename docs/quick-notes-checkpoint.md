# Quick notes (local demo)

Personal notes and each project's notes are separate drawer destinations. They
are not attached task notes, project files, or global assistant memory. Each
screen/editor displays its explicit scope. The session-local repository only
accepts the personal scope and the exact project IDs from the current workspace
catalogue; foreign and absent note IDs are indistinguishable. No real file,
database, account data, server request or persistent note storage is involved.

- Apple Notes-inspired compact glass rows, scope-specific title/body search,
  newest-updated-first stable order, 20-item incremental page expansion.
  Example fixture list of 24 personal notes and 3 per project; all synthetic.
- Create a plain text or Markdown note, optional explicit title or inferred
  first nonempty line; original body/format preserved, Markdown edited as text,
  no rendering/execution. Added/updated dates, explicit dirty state and
  save feedback. Back confirms discarding unsaved changes; deletion separately
  confirms exact note. No automatic save. Local revisions prevent stale edits
  and deletes from silently replacing a newer version.
- QuickNotesBloc stores each scoped page independently. UI routes cannot switch
  scope inside editor; every mutation/result carries exact scope and request
  identity. Same-session lock closes routes and hides contents; saved local
  notes remain until sign-out, then the repo/BLoC are disposed and fresh demo
  records loaded on next login. Unsaved text is intentionally discarded when
  AuthGate closes the session UI on lock.
- No changes to native pairing lab gate or actual Core/legacy note endpoints.
  Actual durable notes, secure owner-authorized sync, voice capture and
  integration with project memory are later slices.

Validation: exact Flutter 3.47.5/Dart 3.13.4, no new dependencies. Cloud source
checkout was reconstructed from exact published 80f4179 after Windows transport
disconnect; no private data or partial Windows worktree was copied. The original
Windows partial worktree remains untouched. Flutter tests/analyze and Android
compile evidence are separately reported; native hardware not invoked.

Final cloud gate: Flutter analyze clean; offline test suite 204 passed, 9 exact
Core TLS opt-in cases intentionally skipped; 9 new quick-note tests included.
The app package lock was enforced and unchanged.
