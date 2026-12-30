# Projects and conversation navigation (demo)

- The Chat tab reopens the last active conversation of the current auth session.
  The side drawer has the personal chat and expandable project groups. Project
  name opens the project overview; a chat row opens that exact chat directly.
  Collapsing a group does not reset its active chat; leaving the Chat tab closes
  the drawer. Project overview: description, summary, progress derived from
  fixture step completion, shared instructions, project context/memory example,
  file-name examples and project chats.
- Immutable typed WorkspaceCatalog validates unique IDs and project membership.
  WorkspaceBloc retains only known exact chat IDs and lazily creates a separate
  ChatBloc for each within the AuthGate session. Each history/proposal is
  independently scoped; project chats use a separate synthetic repository even
  if personal transport has been injected by a test. No foreign chat accepted.
  Switching chats discards unsent composer text rather than copying it to the
  new chat. Existing history is retained within the same unlocked session.
- Lock closes drawer/project detail, unmounts content and preserves workspace
  only under the same auth session. Sign-out disposes all per-chat BLoCs and
  resets to personal chat; demo repositories are recreated for the new session.
- The two named projects, example facts, files and progress are synthetic.
  No real project memory retrieval, files, cross-chat context generation, ACLs,
  remote action authorization, network access or live Core has been enabled.
  Project context is shown only in that project's overview, not injected into
  a generated reply. The demo response remains synthetic. Actual shared memory
  and server authority need later dedicated scoped contracts. Quick notes are
  a separate future slice, not added to task notes or project files.
- Native pairing bridge remains default-off; no device/production key activity.

Tests exercise project membership validation, per-chat message/approval
isolation, typed selection/toggle, rejected foreign IDs, direct chat and project
route, narrow RU/EN and dark tablet navigation, tab return, drawer dismissal,
session lock/sign-out reset. Existing custom proposal flows unchanged.
