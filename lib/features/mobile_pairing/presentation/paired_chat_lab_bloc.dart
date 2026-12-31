import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../mobile_scoped/domain/mobile_scoped_conversation_repository.dart';
import '../../mobile_scoped/domain/mobile_scoped_repository.dart';
import '../domain/mobile_pairing.dart';

/// Explicit developer injection only, never created by an account or app PIN.
/// An already paired synthetic TLS session is valid for one app identity and
/// one foreground route. No production transport configuration exists.
class PairedChatLabAccess {
  PairedChatLabAccess(this.repository) : _bound = repository.activeSession;
  final PairedChatFixtureRepository repository;
  final PairedMobileSession? _bound;
  String? _identity;
  bool _closed = false;
  bool get available {
    final active = repository.activeSession, bound = _bound;
    return !_closed &&
        _identity != null &&
        active != null &&
        bound != null &&
        active.sessionId == bound.sessionId &&
        active.deviceId == bound.deviceId &&
        active.generation == bound.generation &&
        active.actorId == bound.actorId;
  }

  /// A verified fixture session must be the same immutable binding already
  /// reviewed for this route. This is diagnostic evidence, not a new grant.
  bool matchesVerifiedSession(PairedMobileSession verified) {
    final bound = _bound;
    return available &&
        bound != null &&
        verified.deviceId == bound.deviceId &&
        verified.sessionId == bound.sessionId &&
        verified.generation == bound.generation &&
        verified.actorId == bound.actorId &&
        verified.scope == bound.scope &&
        verified.expiresAt.isAtSameMomentAs(bound.expiresAt);
  }

  void observeAppSession(String? id) {
    if (_closed) return;
    if (_identity == null && id != null && id.isNotEmpty) {
      _identity = id;
    } else if (_identity != null && _identity != id) {
      invalidate();
    }
  }

  void invalidate() {
    if (_closed) return;
    _closed = true;
    try {
      repository.clearLocalSession();
    } on PairingFailure {
      // Local view remains closed even if secure storage reports a failure.
    }
  }
}

class PairedChatLabState {
  const PairedChatLabState({
    this.chats = const [],
    this.selected,
    this.history = const [],
    this.nextBefore,
    this.canSend = false,
    this.busy = false,
    this.revoked = false,
    this.intent,
    this.snapshot,
    this.failure,
    this.canPoll = false,
    this.sessionVerified = false,
    this.capabilityVerified = false,
  });
  final List<MobileChat> chats;
  final MobileChat? selected;
  final List<MobileMessage> history;
  final int? nextBefore;
  final bool canSend, busy, revoked, canPoll;

  /// Last exact fixture observations, never authorization or delivery proof.
  final bool sessionVerified, capabilityVerified;
  final MobileTextTurnIntent? intent;
  final MobileTextTurnSnapshot? snapshot;
  final PairingFailureKind? failure;
}

/// No cache outside the route. An invalidation hides every old chat, reply
/// and intent rather than trusting previously rendered data.
class PairedChatLabBloc extends Cubit<PairedChatLabState> {
  PairedChatLabBloc(this.access) : super(const PairedChatLabState()) {
    _subscription = access.repository.invalidations.listen(
      (_) => _invalidate(),
    );
    if (!access.available) _invalidate();
  }
  final PairedChatLabAccess access;
  late final StreamSubscription<void> _subscription;
  int _epoch = 0;
  PairedChatFixtureRepository get _repository => access.repository;

  void _invalidate() {
    if (isClosed || state.revoked) return;
    _epoch++;
    access.invalidate();
    emit(const PairedChatLabState(revoked: true));
  }

  bool _current(int epoch) =>
      !isClosed && !state.revoked && epoch == _epoch && access.available;
  bool _start() {
    if (!access.available) _invalidate();
    return !state.revoked && !state.busy;
  }

  Future<void> refresh() async {
    if (!_start() || state.canPoll) return;
    final epoch = ++_epoch;
    emit(const PairedChatLabState(busy: true));
    try {
      final verified = await _repository.verifySession();
      if (!_current(epoch)) return;
      if (!access.matchesVerifiedSession(verified)) {
        _invalidate();
        return;
      }
      final rows = await _repository.listChats();
      if (_current(epoch)) {
        emit(
          PairedChatLabState(
            chats: List.unmodifiable(rows),
            sessionVerified: true,
          ),
        );
      }
    } on PairingFailure catch (e) {
      if (_current(epoch)) emit(PairedChatLabState(failure: e.kind));
    }
  }

  Future<void> select(MobileChat chat) async {
    if (!_start() ||
        state.canPoll ||
        !state.chats.any((r) => identical(r, chat))) {
      return;
    }
    final epoch = ++_epoch, chats = state.chats;
    final sessionVerified = state.sessionVerified;
    emit(
      PairedChatLabState(
        chats: chats,
        selected: chat,
        busy: true,
        sessionVerified: sessionVerified,
      ),
    );
    try {
      final page = await _repository.loadMessages(chatId: chat.id);
      if (!_current(epoch)) return;
      final cap = await _repository.discoverConversation(chatId: chat.id);
      if (!_current(epoch)) return;
      if (page.chatId != chat.id ||
          cap.chatId != chat.id ||
          !cap.mock ||
          page.items.any((r) => r.chatId != chat.id)) {
        _invalidate();
        return;
      }
      emit(
        PairedChatLabState(
          chats: chats,
          selected: chat,
          history: page.items,
          nextBefore: page.nextBefore,
          sessionVerified: sessionVerified,
          capabilityVerified: true,
          canSend:
              _repository.textFixtureEnabled && cap.canConverse && cap.mock,
        ),
      );
    } on PairingFailure catch (e) {
      if (_current(epoch)) {
        emit(
          PairedChatLabState(
            chats: chats,
            selected: chat,
            failure: e.kind,
            sessionVerified: sessionVerified,
          ),
        );
      }
    }
  }

  Future<void> more() async {
    if (!_start()) return;
    final old = state, chat = old.selected, before = old.nextBefore;
    if (chat == null || before == null) return;
    final epoch = ++_epoch;
    emit(_copy(old, busy: true));
    try {
      final page = await _repository.loadMessages(
        chatId: chat.id,
        before: before,
      );
      if (!_current(epoch)) return;
      final ids = old.history.map((r) => r.id).toSet();
      if (page.chatId != chat.id ||
          page.items.any((r) => r.chatId != chat.id || !ids.add(r.id))) {
        _invalidate();
        return;
      }
      emit(
        PairedChatLabState(
          chats: old.chats,
          selected: chat,
          history: List.unmodifiable([...page.items, ...old.history]),
          nextBefore: page.nextBefore,
          canSend: old.canSend,
          sessionVerified: old.sessionVerified,
          capabilityVerified: old.capabilityVerified,
          intent: old.intent,
          snapshot: old.snapshot,
          canPoll: old.canPoll,
        ),
      );
    } on PairingFailure catch (e) {
      if (_current(epoch)) emit(_copy(old, failure: e.kind));
    }
  }

  Future<void> send(String text) async {
    if (!_start() || !state.canSend || state.canPoll) return;
    final old = state, chat = old.selected;
    if (chat == null) return;
    final MobileTextTurnIntent intent;
    try {
      intent = _repository.prepareTextTurn(chatId: chat.id, text: text);
    } on PairingFailure catch (e) {
      emit(_copy(old, failure: e.kind));
      return;
    }
    await _contact(old, intent, submit: true);
  }

  Future<void> poll() async {
    if (!_start() || !state.canPoll || state.intent == null) return;
    await _contact(state, state.intent!, submit: false);
  }

  Future<void> _contact(
    PairedChatLabState old,
    MobileTextTurnIntent intent, {
    required bool submit,
  }) async {
    final epoch = ++_epoch;
    emit(
      PairedChatLabState(
        chats: old.chats,
        selected: old.selected,
        history: old.history,
        nextBefore: old.nextBefore,
        canSend: old.canSend,
        sessionVerified: old.sessionVerified,
        capabilityVerified: old.capabilityVerified,
        busy: true,
        intent: intent,
      ),
    );
    try {
      final snapshot = await (submit
          ? _repository.submitTextTurn(intent)
          : _repository.pollTextTurn(intent));
      if (!_current(epoch)) return;
      if (snapshot.chatId != intent.chatId ||
          snapshot.clientId != intent.clientId) {
        _invalidate();
        return;
      }
      emit(
        PairedChatLabState(
          chats: old.chats,
          selected: old.selected,
          history: old.history,
          nextBefore: old.nextBefore,
          canSend: old.canSend,
          sessionVerified: old.sessionVerified,
          capabilityVerified: old.capabilityVerified,
          intent: intent,
          snapshot: snapshot,
          canPoll: !snapshot.terminal,
        ),
      );
    } on PairingFailure catch (e) {
      if (!_current(epoch)) return;
      final uncertain =
          e.kind == PairingFailureKind.network ||
          e.kind == PairingFailureKind.timeout ||
          e.kind == PairingFailureKind.unavailable ||
          (!submit && e.kind == PairingFailureKind.rateLimited);
      emit(
        PairedChatLabState(
          chats: old.chats,
          selected: old.selected,
          history: old.history,
          nextBefore: old.nextBefore,
          canSend: old.canSend,
          sessionVerified: old.sessionVerified,
          capabilityVerified: old.capabilityVerified,
          intent: intent,
          canPoll: uncertain,
          failure: e.kind,
        ),
      );
    }
  }

  PairedChatLabState _copy(
    PairedChatLabState old, {
    bool busy = false,
    PairingFailureKind? failure,
  }) => PairedChatLabState(
    chats: old.chats,
    selected: old.selected,
    history: old.history,
    nextBefore: old.nextBefore,
    canSend: old.canSend,
    sessionVerified: old.sessionVerified,
    capabilityVerified: old.capabilityVerified,
    busy: busy,
    intent: old.intent,
    snapshot: old.snapshot,
    canPoll: old.canPoll,
    failure: failure,
  );

  @override
  Future<void> close() async {
    _epoch++;
    await _subscription.cancel();
    access.invalidate();
    if (!state.revoked) emit(const PairedChatLabState(revoked: true));
    return super.close();
  }
}
