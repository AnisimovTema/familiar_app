# Reviewed Familiar integration into main

This integration is based on actual main `db874f4c325b42ddcc8fc0e58550bd2111876e97` after PR #1. All 24 pull requests were marked merged, but most targeted intermediate branches rather than main. The integration uses ordinary merge commits, preserving all 24 reviewed head commits and their 24 owner-created merge commits (24/24 ancestry assertions for each), including the separately merged organizer lifecycle, project organizer, credits, plugin revision comparison, graph viewport, and file-management branches. All 25 public branch tips at the audit were ancestors of the candidate. Existing branch history is not rewritten.

| PR | Reviewed head | Owner merge |
| --- | --- | --- |
| 1 | c972b2a | db874f4 |
| 2 | 0e95717 | 37779c9 |
| 3 | a803277 | e1962b1 |
| 4 | 082ebdb | 0d8947a |
| 5 | 2fc378b | d303223 |
| 6 | ffc45a4 | b60ad30 |
| 7 | ffb20a7 | 65adc2d |
| 8 | 99e11c9 | 48bb775 |
| 9 | 9977da1 | 49f3412 |
| 10 | d05841d | 807d56f |
| 11 | 7741da0 | c74a52d |
| 12 | 180047c | adade36 |
| 13 | 73d067a | a5b4969 |
| 14 | 96ae1ae | f74c0d7 |
| 15 | 0bd4590 | 2049310 |
| 16 | 78bca62 | beef660 |
| 17 | f12cd48 | 8878864 |
| 18 | bb4caff | ed69027 |
| 19 | 02a36ba | 9fa08f1 |
| 20 | d92c11c | f4fbb83 |
| 21 | 5fa2f4c | 220f7af |
| 22 | 73fb14b | d541b72 |
| 23 | 20bd312 | 82bbc0f |
| 24 | 230c317 | 65125a3 |

## Integration decisions

Scoped pairing adapters remain separate: notes JSON operations and receipt recovery, organizer/schedule/project organizer read-only GET, original exact grants, session/generation/actor binding and TLS boundaries. Preserve typed SDK tooling and artwork notices; profile preserves runtime settings, plugin and credits entries and explicit read-only fixture labels. The existing app session identity now fences unopened injected organizer/schedule providers at identity acquisition (previously identified integration gap), so a later account cannot reuse their cache or issue stale reads. New regression exercises actual app entry, untouched scopes, signout, and new session. Project organizer uses the same custom tile/vector glyphs and shared achromatic canvas selected by the owner; assertion follows shared constants rather than superseded palette. Four fixture repository constructors use initializing formals compatible with the approved SDK, with no wire or authority change.

## Verification

- Flutter 3.47.5 / Dart 3.13.4: offline enforced-lockfile resolution, clean FlutterGen regeneration, unchanged generated file and lockfile, analyzer clean.
- Targeted project, accessibility and unopened-session tests: 14/14. Full offline suite: 447 passed, 22 existing opt-in skips.
- Separate current Linux native TinyASR ABI10 + exact pinned public model/fixture tests: 2/2; synthetic 5.76 s voice clip, exact recognition, silence/cancel/reuse, load 461 ms, chunk decode+IPC 795 ms, 14 partial / 2 commit / 2 EOU. No real microphone, user audio or networking. These are offline synthetic figures, not dialogue/device latency.
- Actual offscreen project route captures: 3/3 including 390dp light, 320dp dark with 150% text, 820dp dark; six frames. Scrolled enlarged layout remains reachable. These are Flutter renders, not signed/device builds.
- 51 approved SVGs remain byte-identical (48,180 bytes), no extra artwork, binary, model or WAV added. No private data.

The default product still operates as a synthetic demo; no live Core device authorization, actual microphone capture, real file exchange, tool execution, physical Android/iOS device build, or production service integration is implied. Actual isolated fixture interop was verified at its individual milestones; this integration does not start Core or a scheduler.
