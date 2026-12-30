# Voice interaction UX (silent demo)

The chat now has a compact, accessible voice control in the shared glass
style, marked as demo and explicitly stating no microphone is used. It
does not request mic/media permissions, record audio, play speech, store
audio, append a fake message to ChatRepository, contact Core, or open a
live call. The native pairing gate remains disabled.

- Hold the primary microphone pointer; display only synthetic partial
  transcript. A release requires at least 250ms and no lock/cancel gesture;
  short taps, non-primary mouse buttons, foreign/second pointer updates,
  pointer cancel/loss and unexpected displacement cannot submit.
- Swipe up 72 logical pixels with vertical dominance to lock. That pointer's
  release is **never** a submit. Horizontal displacement 72px (ties prefer
  cancel), or downward displacement past threshold, cancels for safety.
  Final displacement is evaluated on release too.
- Hands-free explicit button and accessibility semantics let the user
  start in locked state without holding. Separate visible stop-and-send and
  cancel buttons are available only in the relevant state. During synthetic
  response, interrupt is explicit and leaves an interrupted state, with no
  later reply from the cancelled turn. Haptic feedback on state boundaries.
- Typed state phases idle/listening/locked/transcribing/assistantSpeaking/
  interrupted/error; default capture and transport interfaces unavailable.
  The separately injected demo adapter emits fixed sample text and manages
  cancellable timers only. All capture/finish/reply frames must carry exact
  scoped chat/session identity and be explicitly synthetic; stale results,
  foreign data and non-demo payloads are rejected. No duplicate finish or
  submit, no automatic retry, no action inference.
- Voice BLoC belongs to the current chat widget, not the long-lived chat
  repository. Drawer/detail overlay, tab leave, app inactive/background,
  chat/locale change, PIN lock, sign-out and widget disposal invalidate the
  session. Previously typed chat content/proposals remain independent;
  no voice fixture leaks between projects or after lock.
- Real microphone capture/playback, ASR/TTS, audio permissions, streaming
  transport, a call interface, native/iOS and physical latency/prosody
  measurements are separate future milestones. No actual user audio tested.

Tests: gesture thresholds and deterministic typed transitions, wrong scope
and late async updates, explicit lock/stop/cancel, real app entry on narrow
English and dark Russian tablet, primary/secondary pointer safety,
accessibility label and hands-free, drawer/project/notes/tab navigation,
background with/without PIN, sign-out. Android build only; iOS remained
unbuilt. No new dependencies.
