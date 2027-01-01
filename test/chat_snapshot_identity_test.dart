import 'dart:async';

import 'package:familiar/features/chat/domain/chat_repository.dart';
import 'package:familiar/features/chat/domain/outgoing_receipt.dart';
import 'package:familiar/features/chat/presentation/chat_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _Intent {
  const _Intent(this.chat, this.turn, this.text);
  final String chat, turn, text;
  String get optimistic => '$turn:user';
  ChatMessage user([String? id, String? input]) => ChatMessage(
    id: id ?? optimistic,
    role: MessageRole.user,
    text: input ?? text,
  );
  ChatMessage assistant(String id, String content) =>
      ChatMessage(id: id, role: MessageRole.assistant, text: content);
  TurnSnapshot snapshot(
    List<ChatMessage> rows, {
    String? accepted,
    bool finalResult = false,
    String? foreignChat,
    String? foreignTurn,
    List<OutgoingReceiptEvidence> receipts = const [],
    List<ChatProposal> proposals = const [],
  }) => TurnSnapshot(
    chatId: foreignChat ?? chat,
    turnId: foreignTurn ?? turn,
    messages: rows,
    acceptedUserMessageId: accepted,
    isFinal: finalResult,
    outgoingReceipts: receipts,
    proposals: proposals,
  );
}

class _Repository implements ChatRepository {
  _Repository(this.script);
  final Stream<TurnSnapshot> Function(_Intent) script;
  @override
  Stream<TurnSnapshot> send({
    required String chatId,
    required String text,
    required String turnId,
    required ChatTurnMode mode,
  }) => script(_Intent(chatId, turnId, text));
  @override
  Future<ProposalReceipt> decide({
    required ChatProposal proposal,
    required ProposalDecision decision,
  }) async => throw const ChatFailure(ChatFailureKind.unsupported);
}

class _Verifier implements OutgoingReceiptVerifier {
  @override
  final scope = const OutgoingReceiptScope(
    actorId: 'fixture-owner',
    deviceId: 'fixture-device',
    sessionId: 'fixture-session',
    generation: 1,
    grantEpoch: 1,
    recipientId: 'fixture-recipient',
  );
  @override
  OutgoingReceiptOrigin get origin => OutgoingReceiptOrigin.synthetic;
  final issued = <OutgoingReceiptEvidence>{};
  int verifyCalls = 0;
  OutgoingReceiptEvidence issue(_Intent x, String row, {bool read = false}) {
    final e = OutgoingReceiptEvidence(
      scope: scope,
      chatId: x.chat,
      turnId: x.turn,
      messageId: row,
      inputDigest: outgoingInputDigest(x.text),
      acceptedAt: 1,
      deliveredAt: 2,
      readAt: read ? 3 : null,
      recipientAckSupported: true,
    );
    issued.add(e);
    return e;
  }

  @override
  bool verify(OutgoingReceiptEvidence evidence) {
    verifyCalls++;
    return issued.contains(evidence);
  }
}

Future<ChatState> submit(
  ChatBloc bloc, {
  String text = 'synthetic request',
}) async {
  final done = bloc.stream.firstWhere(
    (s) => !s.isSending && s.messages.isNotEmpty,
  );
  bloc.add(ChatSubmitted(text));
  return done;
}

void protocol(ChatState state) {
  expect(state.error, isTrue);
  expect(state.failure?.kind, ChatFailureKind.protocol);
  expect(state.isSending, isFalse);
}

void main() {
  test('original cross-role collision does not replace optimistic row or verify receipt/publish proposal or reaction', () async {
    final verifier = _Verifier();
    final repo = _Repository((x) async* {
      final row = x.user('server:21');
      yield x.snapshot(
        [row, x.assistant(row.id, 'malformed')],
        accepted: row.id,
        finalResult: true,
        receipts: [verifier.issue(x, row.id, read: true)],
        proposals: [
          ChatProposal(
            id: 'bad',
            chatId: x.chat,
            turnId: x.turn,
            messageId: row.id,
            title: 'fixture',
            details: 'fixture',
            isDemo: true,
          ),
        ],
      );
    });
    final bloc = ChatBloc(
      repo,
      receiptVerifier: verifier,
      enableDemoReactions: true,
    );
    addTearDown(bloc.close);
    final result = await submit(bloc);
    protocol(result);
    expect(result.messages.single.role, MessageRole.user);
    expect(result.messages.single.text, 'synthetic request');
    expect(result.messages.single.id, endsWith(':user'));
    expect(result.outgoing.keys, [result.messages.single.id]);
    expect(result.outgoing.values.single.kind, OutgoingStatusKind.unknown);
    expect(result.outgoing.values.single.checkCount, 0);
    expect(verifier.verifyCalls, 0);
    expect(result.proposals, isEmpty);
    expect(result.demoReactions, isEmpty);
  });
  for (final (name, rows) in <(String, List<ChatMessage> Function(_Intent))>[
    ('duplicate same user', (x) => [x.user(), x.user()]),
    (
      'duplicate same assistant',
      (x) => [x.user(), x.assistant('a', '1'), x.assistant('a', '2')],
    ),
    ('optimistic ID for assistant', (x) => [x.assistant(x.optimistic, 'bad')]),
    ('foreign unaccepted user ID', (x) => [x.user('unexpected')]),
    ('wrong user input', (x) => [x.user(null, 'different')]),
    ('empty assistant ID', (x) => [x.user(), x.assistant('', 'bad')]),
    ('oversize assistant ID', (x) => [x.user(), x.assistant('a' * 129, 'bad')]),
  ]) {
    test('$name fails in partial without processing later terminal', () async {
      var late = false;
      final bloc = ChatBloc(
        _Repository((x) async* {
          yield x.snapshot(rows(x));
          late = true;
          yield x.snapshot([
            x.user(),
            x.assistant('b', 'late'),
          ], finalResult: true);
        }),
      );
      addTearDown(bloc.close);
      final result = await submit(bloc);
      protocol(result);
      expect(result.messages.single.id, endsWith(':user'));
      expect(result.outgoing.values.single.checkCount, 0);
      expect(late, isFalse);
    });
  }
  test('malformed terminal preserves last valid partial and its existing one check, rejects attempted new read', () async {
    final verifier = _Verifier();
    late ChatMessage user, partial;
    final bloc = ChatBloc(
      _Repository((x) async* {
        user = x.user('server:21');
        partial = x.assistant('server:22', 'valid partial');
        yield x.snapshot(
          [user, partial],
          accepted: user.id,
          receipts: [verifier.issue(x, user.id)],
        );
        yield x.snapshot(
          [user, x.assistant(user.id, 'bad overwrite')],
          accepted: user.id,
          finalResult: true,
          receipts: [verifier.issue(x, user.id, read: true)],
        );
      }),
      receiptVerifier: verifier,
      enableDemoReactions: true,
    );
    addTearDown(bloc.close);
    final result = await submit(bloc);
    protocol(result);
    expect(result.messages, [same(user), same(partial)]);
    expect(result.outgoing[user.id]!.checkCount, 1);
    expect(verifier.verifyCalls, 1);
    expect(result.demoReactions, isEmpty);
  });
  for (final (name, bad) in <(String, TurnSnapshot Function(_Intent))>[
    (
      'accepted identity changed',
      (x) => x.snapshot(
        [x.user('server:other'), x.assistant('server:a', 'final')],
        accepted: 'server:other',
        finalResult: true,
      ),
    ),
    (
      'accepted row omitted',
      (x) => x.snapshot(
        [x.assistant('server:a', 'final')],
        accepted: 'server:u',
        finalResult: true,
      ),
    ),
    (
      'accepted metadata omitted',
      (x) => x.snapshot([
        x.user('server:u'),
        x.assistant('server:a', 'final'),
      ], finalResult: true),
    ),
    (
      'accepted user text changed',
      (x) => x.snapshot(
        [x.user('server:u', 'bad'), x.assistant('server:a', 'final')],
        accepted: 'server:u',
        finalResult: true,
      ),
    ),
    (
      'retired optimistic ID used for assistant',
      (x) => x.snapshot(
        [x.user('server:u'), x.assistant(x.optimistic, 'bad')],
        accepted: 'server:u',
        finalResult: true,
      ),
    ),
  ]) {
    test('$name preserves last accepted row and partial', () async {
      late ChatMessage user, partial;
      final bloc = ChatBloc(
        _Repository((x) async* {
          user = x.user('server:u');
          partial = x.assistant('server:a', 'partial');
          yield x.snapshot([user, partial], accepted: user.id);
          yield bad(x);
        }),
      );
      addTearDown(bloc.close);
      final result = await submit(bloc);
      protocol(result);
      expect(result.messages, [same(user), same(partial)]);
      expect(result.outgoing.keys, [user.id]);
      expect(result.outgoing[user.id]!.kind, OutgoingStatusKind.accepted);
      expect(result.outgoing[user.id]!.checkCount, 0);
    });
  }
  test(
    'ABA role change after assistant row absent is denied before accepted bind',
    () async {
      final bloc = ChatBloc(
        _Repository((x) async* {
          yield x.snapshot([x.user(), x.assistant('server:a', 'partial')]);
          yield x.snapshot([x.user()]);
          yield x.snapshot(
            [x.user('server:a')],
            accepted: 'server:a',
            finalResult: true,
          );
        }),
      );
      addTearDown(bloc.close);
      final result = await submit(bloc);
      protocol(result);
      expect(result.messages.single.id, endsWith(':user'));
      expect(result.outgoing.keys, [result.messages.single.id]);
      expect(result.outgoing.values.single.checkCount, 0);
    },
  );
  for (final target in ['retired-optimistic', 'retired-partial']) {
    test('prior turn $target cannot be reused after it disappears', () async {
      var calls = 0;
      late String retired;
      final bloc = ChatBloc(
        _Repository((x) async* {
          if (calls++ == 0) {
            retired = target == 'retired-optimistic'
                ? x.optimistic
                : 'partial:retired';
            yield x.snapshot([
              x.user(),
              x.assistant('partial:retired', 'partial'),
            ]);
            yield x.snapshot(
              [x.user('server:1'), x.assistant('server:2', 'final')],
              accepted: 'server:1',
              finalResult: true,
            );
          } else {
            yield x.snapshot([
              x.user(),
              x.assistant(retired, 'bad'),
            ], finalResult: true);
          }
        }),
      );
      addTearDown(bloc.close);
      final first = await submit(bloc);
      expect(first.error, isFalse);
      expect(first.messages.map((m) => m.id), ['server:1', 'server:2']);
      final second = await submit(bloc, text: 'next');
      protocol(second);
      expect(second.messages.take(2), first.messages);
      expect(second.messages.last.role, MessageRole.user);
      expect(second.messages.last.text, 'next');
      expect(second.messages.length, 3);
      expect(second.outgoing.values.every((s) => s.checkCount == 0), isTrue);
    });
  }
  test('valid optimistic echo and canonical replacement, stable role partial→terminal, separate explicit receipts', () async {
    final verifier = _Verifier();
    final observed = <ChatState>[];
    final bloc = ChatBloc(
      _Repository((x) async* {
        // A bad foreign snapshot does not poison current scope.
        yield x.snapshot(
          [x.user(), x.assistant(x.optimistic, 'bad')],
          foreignChat: 'foreign',
          finalResult: true,
        );
        yield x.snapshot([x.user(), x.assistant('server:a', 'partial')]);
        yield x.snapshot(
          [x.user(), x.user('server:u'), x.assistant('server:a', 'more')],
          accepted: 'server:u',
          receipts: [verifier.issue(x, 'server:u')],
        );
        yield x.snapshot(
          [x.user('server:u'), x.assistant('server:a', 'complete')],
          accepted: 'server:u',
          finalResult: true,
          receipts: [verifier.issue(x, 'server:u', read: true)],
        );
      }),
      receiptVerifier: verifier,
      enableDemoReactions: true,
    );
    addTearDown(bloc.close);
    final subscription = bloc.stream.listen(observed.add);
    addTearDown(subscription.cancel);
    final result = await submit(bloc);
    expect(result.error, isFalse);
    expect(result.messages.map((m) => m.id), ['server:u', 'server:a']);
    expect(result.messages.last.text, 'complete');
    expect(result.outgoing.keys, ['server:u']);
    expect(result.outgoing['server:u']!.checkCount, 2);
    expect(result.demoReactions.keys, containsAll(['server:u', 'server:a']));
    expect(
      observed.where((s) => s.outgoing['server:u']?.checkCount == 1),
      isNotEmpty,
    );
    expect(
      observed.every(
        (s) => s.messages.where((m) => m.role == MessageRole.user).length == 1,
      ),
      isTrue,
    );
  });
  test('close before late malformed snapshot performs no receipt or state publication', () async {
    final entered = Completer<void>(), release = Completer<void>();
    final verifier = _Verifier();
    final seen = <ChatState>[];
    final bloc = ChatBloc(
      _Repository((x) async* {
        entered.complete();
        await release.future;
        yield x.snapshot(
          [x.user('server:u'), x.assistant('server:u', 'bad')],
          accepted: 'server:u',
          finalResult: true,
          receipts: [verifier.issue(x, 'server:u', read: true)],
        );
      }),
      receiptVerifier: verifier,
    );
    final sub = bloc.stream.listen(seen.add);
    bloc.add(const ChatSubmitted('synthetic request'));
    await entered.future;
    final close = bloc.close();
    release.complete();
    await close;
    await sub.cancel();
    expect(verifier.verifyCalls, 0);
    expect(
      seen.every((s) => s.messages.every((m) => m.id != 'server:u')),
      isTrue,
    );
  });
}
