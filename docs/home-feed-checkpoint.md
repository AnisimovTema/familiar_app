# Familiar Home / quick widgets checkpoint

Offline synthetic feed, no live location, notifications, personal data or Core
activity. The app still starts behind the existing demo authentication gate.

- Home groups are ordered Needs attention, Today, Yesterday and Recent (no
  separate day-before-yesterday group). Attention always stays visible and
  expanded; other groups can collapse without losing loaded pages. Dates are
  local calendar-day boundaries, including year/month transitions. Attention
  has precedence irrespective of age. Future-dated non-attention entries are
  not silently classified as history.
- Typed HomeFeedRepository and FeedPage use a scoped group, local anchor, an
  opaque cursor, limit 20, and stable feed ids. Initial requests only load
  expanded groups; closed groups load on demand. More and retry are contextual.
  Overlapping pages deduplicate, chronology descending with a deterministic id
  tie break, and inconsistent cross-group identities never displace attention.
  Invalid or looping cursors fail closed with retry/refresh. In-flight older
  pages after refresh cannot overwrite the fresh generation. The demo fixture
  produces 26 historical sample entries to exercise paging, not actual history.
- Feed cards display source, local timestamp, state and text. Synthetic
  details are view-only; the demo proposal card and Quick chat navigate to
  the existing chat tab without sending a command or creating a proposal.
- Reusable GlassPanel and responsive 1/2/4-column quick widgets inherit
  the porcelain/sakura and dark/system palette, translucent surfaces,
  24px radius and 8px spacing; high-contrast disables translucent blur.
  Three icon-only navigation destinations retain semantic labels and stable ids.
  Physical-device visual performance and actual native Liquid Glass remain unverified.
- Timer, stopwatch and weather are clearly marked previews. No timer runs,
  notifications are not scheduled, and weather/location are not queried.
  The editor adds, hides and moves widgets; session-scoped Home BLoC retains
  choices across tabs and PIN lock, clears on sign-out. No persistence or
  external action is claimed.
- Locking removes the unlocked view and dismisses app-owned home preview/editor
  routes; chat/home state stays tied to the same demo session. Native app
  switcher/privacy cover and real server permissions remain future gates.

A real feed repository, validated organizer/notification/timer backend,
weather permissions, persistent widget preferences and long-list sliver
optimization are future work. No new dependencies are needed for this slice.
