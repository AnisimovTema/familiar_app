# Profile: memory and development — memory and knowledge graph (demo)

Four blocks in the approved order: compact Knowledge graph, Skills, Training,
then an initially expanded Memory history. Skills/training are disabled and
marked in development; no unsupported capability is advertised. The profile
tile opens this feature.

## Memory

- 43 synthetic facts about imaginary example projects, no account owner data.
- Active origin: explicit user-requested example; passive: inferred example.
  Origin and source are distinct from review status (not reviewed, confirmed,
  corrected), including active facts that still need review and passive facts
  already confirmed. Only original passive inference has a synthetic confidence
  score; it is not confidence in present truth.
- Cards display fact, origin/review, group, source, added date and tags.
  Detail shows explicit linked facts and relationship labels. Confirm and correct
  are local only; correction changes fact/tags and records corrected date, while
  retaining original origin/source/score/date. Forget has a clear confirmation,
  deletes only that demo item and its incident links, and updates counts/graph/
  cached relations. No inferred model update, retrieval, privacy/deletion promise
  or real memory operation.
- Initial page 20 latest facts, stable newest-first created date + ID keyset
  cursor. Further 20 only on Show more. Overlapping identical IDs deduplicated;
  backward/repeated cursor, mismatched key, over-limit, invalid graph/detail
  and premature terminal page fail closed. Graph and detail are loaded on
  demand. Fast top button always available, memory group can be collapsed.
- Mutable data and caches live in a single session-owned MemoryBloc and in-memory
  demo repository. AuthGate closes pushed details/editor/dialogs on gate and
  routes additionally hide data on locked stage; correction survives lock
  and is cleared by sign-out. No actual persistence or OS privacy screen.

## Knowledge graph

- Separate screen draws 43 synthetic nodes, 4 actual fixture groups, and 29
  explicit fixture edges initially; counts derive from actual dataset. Maximum
  60 nodes and no duplicate/self/dangling links accepted. Forget removes the
  node and incident edges; correction updates the label. Coordinates are a
  deterministic illustrative 3D cluster layout; graph edge existence is
  independent of geometric distance. No BGE-M3, no vector store or embeddings,
  no real semantic similarity metric, and no fabricated brain anatomy.
- Perspective projection with depth ordering, selection hit testing, drag
  rotation and pinch zoom. Camera yaw wraps, pitch clamps, zoom 0.65–2.5;
  no autoplay or animation, accessible rotation/tilt/zoom/reset buttons and
  textual node list with selection and related facts. Highlight selected node
  and incident explicit links. Counts and selected details use real fixture
  records, not decorative placeholders.
- RU/EN, system dark/light, shared GlassFeaturePage and GlassPanel (24 radius,
  8 gap), 320px and tablet layout, high contrast/reduced-motion fallback via
  text and controls. No extra dependency or GPU/3D engine.

No real memory API, no personal data, no production token/endpoint, no actual
learning, skills, graph vector distances, or model connection. Physical iOS/
Android display and native privacy verification remain separate.