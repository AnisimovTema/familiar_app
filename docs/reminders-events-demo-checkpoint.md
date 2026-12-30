# Profile: reminders and events (local demo)

The profile opens the new Schedule feature. Reminders are intended notification
times; events are local dates or optional periods, not reminders themselves.
An event may explicitly create an associated reminder at or before event
start. The linked reminder is a separate record with independent status and
stable reciprocal IDs; it is not an implicit notification. Editing the event
can adjust or remove the association, preserves the existing linked ID/status
if retained, and never automatically dismisses/completes the linked record.
The event's recurrence is a separate rule; linked reminder does not inherit
occurrences. No real schedule is created.

## Behavior

- Chronological overdue (active reminders only, oldest first), upcoming/current
  (active future reminders/events and currently ongoing events, earliest first),
  and recent (past events and completed/dismissed entries, most recent scheduled
  time first). A past event is not an overdue obligation. No statuses change
  automatically. Manual refresh recalculates groups against the current local
  clock.
- Filters by type, active/completed/dismissed status, and date (all dates, today,
  next seven calendar days including today, elapsed dates). Period filters
  include overlap with the date window. Expand/collapse groups.
- Manual create/edit with title, local date/time, event optional end and linked
  reminder, note and typed repeat rule (none/daily/weekly/monthly). Date and
  time pickers select calendar values, no full calendar view. End must be >=
  start. Linked reminder must be <= event start; timezone conversion and
  real calendar/recurrence semantics require future integration.
- Complete/dismiss/reopen locally. Postpone active reminder by an hour after
  max(current time, existing reminder time); cannot postpone a linked reminder
  beyond the event start. Event date/period changed only by explicit editor.
- Repository validates item kind, date/time, stable IDs, associations and caps
  at 100 local records. Event plus optional reminder created atomically; duplicate
  IDs or inconsistent associations fail closed in BLoC. No persistence or
  pagination necessary for this bounded demo. No background timer or recurring
  occurrence generation.
- Profile tile, disabled future system calendar action with explanation,
  RU/EN copy, shared translucent GlassPanel/GlassFeaturePage, 24 radius/8 gap,
  compact list and two columns for short cards at tablet width. Light/dark
  system theme supported.
- Session stores only volatile local demo data through ScheduleBloc and
  DemoScheduleRepository, survives tab navigation and PIN lock, clears on
  sign-out. Pushed routes are auth-masked; AuthGate closes editor and native
  date/time picker when locked. This is not a native privacy screen.
- No Core API calls/writes, no system calendar permissions or synchronization,
  no notification scheduling, no real user events or actual reminder delivery.
  A future integration should use the user's system calendar and explicit
  reviewed Core permission rather than a second complete calendar.