# Profile: Memory and development — Skills and Training (local demo)

The existing four-block order is preserved: Knowledge graph, Skills, Training,
then initially expanded Memory. Skills and Training now open separate demo
routes, with counts derived from their local fixtures. There is no plugin tile
and no real Core connection. Repositories and BLoC are scoped to one auth session;
state survives tab/navigation/PIN lock and clears on sign-out. The route guard
masks gated content, and AuthGate dismisses editor/review/import dialogs. This
is not an OS privacy screen.

## Skills

- Reusable instruction text for workflow, tools, constraints and result check.
  No tool invocation, code/Markdown execution, parsing into actual agent
  permissions or automatic activation. Fixture template contains purpose,
  workflow, tools, constraints and check sections. No artificial claims of
  semantic validation.
- Original author and each version's author are separate: owner (demo), Eva,
  Assistessa or other with explicit short author label. Stable skill and version
  IDs, version number, exact instruction bytes/text, created date, version note,
  review status and reviewer/date/note for explicit local decisions. Fixture
  use count/last sample use are clearly synthetic and never increment on local
  review/edit/export or training acceptance.
- Catalog statuses planned, learning, review, approved locally, disabled. Import
  starts as a draft, start learning or submit for review explicitly; approve/
  reject confirmation is bound to the exact current pending version. Saving a
  revision creates a new immutable draft and never inherits an executable or
  approved-current state; older approved pointer stays historical. Superseded
  pending version can never be reviewed; reject requires a new revision before
  resubmit. Disable, archive disabled, restore as disabled; archived items cannot
  edit/approve. No deletion or actual runtime.
- Import pasted text or explicitly load a local sample into a real editable
  TextFormField. Replacing unsaved text with a fixture requires confirmation.
  Lightweight Markdown heading, YAML key and fenced code keyword/literal
  highlighting with normal cursor, selection, text input and IME composing text
  intact. Not a complete IDE or code execution environment. Version size bounded
  to 16000 code units; 60 skills/20 versions per skill in local demo, no pagination.
- Select an exact current or historical version for local export preview with
  selectable text. Explicit copy uses system Clipboard; tested with mocked
  platform channel. Native Share Sheet, file import/export and external
  communications are not implemented or implied. No automatic clipboard write.

## Training

- Separate queue from personal tasks and assignments: planned, in progress,
  paused, review, completed. Local create/edit plan contains title, objective,
  materials, practice, checks, results, optional existing result skill. Explicit
  transitions start/pause/resume/submit/return/accept. Practice/check/results
  required to submit/accept; editing review/completed plan is blocked; review can
  return to in progress. History records local transitions and edits. Maximum
  50 local training records, bounded history (100 entries).
- Linked result skill is a reference only; accepted training cannot approve,
  activate, execute or change linked skill/version/usage. Historical link to an
  archived skill can remain; new links to archived/missing skills rejected.
- No actual model training, self-learning, remote files, external tools or
  background operations. Everything is synthetic and clearly labeled.

RU/EN labels, shared GlassFeaturePage and GlassPanel (24 radius/8 gap), responsive
narrow/tablet layout and dark/system theme. Tests cover actual profile entry,
author/version/review invariants, syntax text/selection/composition, local export,
training transitions, filters/counts, PIN modal gating and signout. Physical
iOS/Android execution and native share/file integrations remain unverified.