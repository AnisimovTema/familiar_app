# Profile and organizer checkpoint

Familiar profile shows a clearly offline, synthetic Assistessa status and user
card, preserving existing authentication settings. Other profile sections
remain marked in development. Goals, tasks and assignments opens its own
responsive glass list, then detail and editor routes.

## Semantics

- Personal tasks: the user's own things to do.
- Assignments: work for Assistessa; in this demo, nothing is actually sent.
- Goals: complex assignments with one or more explicit steps. Active goals sort
  above completed goals, then priority, due date and stable ID.
- Any item can have optional subtasks. Item progress is completed steps divided
  by total steps; status is derived from these steps, not an AI estimate. A
  step-less item has a directly editable status (planned / in progress / done).
- Filter all sections by status, collapse groups, expand/check individual steps.
- The plus button opens a local create form; edit preserves item type and stable
  ID. Title, priority, optional due date, notes and newline-separated steps can
  be edited. Unchanged step titles retain ID/check state; renamed steps are new
  unchecked steps. Goal requires one step, each title unique and bounded.
- Notes and local change history are distinct; history records only demo changes.
  IDs are stable during one session; there are no duplicate item IDs, no
  pagination because the synthetic repository is capped at 100 items/20 steps per
  item/100 changes per item. These are demo limits, not Core limits.

OrganizerDemoRepository and OrganizerBloc are created once per auth session;
state survives tab switches, detail navigation and PIN lock, is discarded on
sign-out, and is not stored on disk. All pushed organizer routes have an auth
mask on lock; AuthGate also removes app-owned routes (including editor and date
picker) upon gating, with resumed lifecycle covered in widget tests. This is
not an OS-native privacy screen. No real Core connection, write endpoint, task
execution, calendar, notifications, actual owner data, or model-generated
progress has been added. RU/EN text labels, light/dark system theme, shared
GlassPanel radius 24, 8 gap; short cards use two columns when width allows,
long and stepped items remain full width.