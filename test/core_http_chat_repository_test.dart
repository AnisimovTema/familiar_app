import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:familiar/features/chat/data/core_http_chat_repository.dart';
import 'package:familiar/features/chat/domain/chat_client_id.dart';
import 'package:familiar/features/chat/domain/chat_repository.dart';
import 'package:familiar/features/chat/domain/outgoing_receipt.dart';
import 'package:familiar/features/chat/presentation/chat_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _chatId = '7';
const _clientId = 'client-fixture-001';
const _token = 'fixture-owner-token';

class _Tokens implements CoreOwnerTokenProvider {
  _Tokens([this.token = _token]);
  final String? token;
  final chats = <int>[];

  @override
  Future<String?> readOwnerTokenForChat(int chatId) async {
    chats.add(chatId);
    return token;
  }
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> _accepted({
  int turn = 11,
  int user = 21,
  int assistant = 22,
  String state = 'queued',
}) => {
  'id': turn,
  'state': state,
  'user_message': user,
  'assistant_message': assistant,
};

Map<String, dynamic> _status({
  int turn = 11,
  int chat = 7,
  int user = 21,
  int assistant = 22,
  int? messageId,
  String state = 'complete',
  String? messageState,
  String content = 'Final',
  String mode = 'normal',
}) => {
  'id': turn,
  'chat_id': chat,
  'user_message': user,
  'assistant_message': assistant,
  'mode': mode,
  'state': state,
  'cancel_requested': state == 'interrupted',
  'cancelled': state == 'interrupted',
  'message': {
    'id': messageId ?? assistant,
    'state': messageState ?? state,
    'content': content,
  },
};

Map<String, dynamic> _row(
  int id, {
  int chat = 7,
  String role = 'assistant',
  String state = 'complete',
}) => {
  'id': id,
  'chat_id': chat,
  'role': role,
  'kind': 'message',
  'content': 'Message $id',
  'state': state,
  'created_at': '2026-12-30 00:00:00',
  'idea_id': null,
  'request_refs': [],
  'has_details': false,
  'idea_state': null,
};

CoreHttpChatRepository _repository(
  http.Client client, {
  _Tokens? tokens,
  Uri? origin,
  Duration requestTimeout = const Duration(seconds: 2),
  Duration turnTimeout = const Duration(seconds: 4),
  Duration retryDelay = Duration.zero,
}) => CoreHttpChatRepository(
  origin: origin ?? Uri.parse('https://fixture.invalid'),
  authorizedChatId: 7,
  client: client,
  tokenProvider: tokens ?? _Tokens(),
  requestTimeout: requestTimeout,
  turnTimeout: turnTimeout,
  retryDelay: retryDelay,
);

Stream<TurnSnapshot> _send(
  CoreHttpChatRepository repository, {
  String chatId = _chatId,
  String text = 'Hello',
  String clientId = _clientId,
  ChatTurnMode mode = ChatTurnMode.message,
}) => repository.send(chatId: chatId, text: text, turnId: clientId, mode: mode);

TypeMatcher<ChatFailure> _failure(ChatFailureKind kind) =>
    isA<ChatFailure>().having((e) => e.kind, 'kind', kind);

void main() {
  test('client ids have 128-bit random format and do not repeat in sample', () {
    final ids = List.generate(256, (_) => newChatClientId());
    expect(ids.every((id) => RegExp(r'^[0-9a-f]{32}$').hasMatch(id)), isTrue);
    expect(ids.toSet().length, ids.length);
  });

  test(
    'RC7 scoped POST and full status snapshots preserve origin and stable ids',
    () async {
      final tokens = _Tokens();
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        expect(request.url.host, 'fixture.invalid');
        expect(request.headers['authorization'], 'Bearer $_token');
        expect(request.followRedirects, isFalse);
        if (request.method == 'POST') {
          expect(request.url.path, '/v1/chats/7/turns');
          expect(request.url.hasQuery, isFalse);
          expect(jsonDecode(request.body), {
            'client_id': _clientId,
            'text': 'Hello',
            'mode': 'normal',
          });
          return _json(_accepted(), 202);
        }
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/chats/7/turns/11');
        expect(request.url.queryParameters['client_id'], _clientId);
        expect(request.url.queryParameters['wait_ms'], '1000');
        if (requests.length == 2) {
          expect(request.url.queryParameters['previous'], 'queued');
          expect(request.url.queryParameters['after'], '-1');
          return _json(_status(state: 'running', content: '🌸'));
        }
        expect(request.url.queryParameters['previous'], 'running');
        expect(request.url.queryParameters['after'], '1');
        return _json({
          ..._status(content: 'Final'),
          // Backend handoff metadata remains inert.
          'route': 'web_open_pending108',
          'web_action_id': 'not-an-authorization',
        });
      });
      addTearDown(client.close);
      final events = await _send(_repository(client, tokens: tokens)).toList();
      expect(events.length, 2);
      expect(tokens.chats, [7, 7, 7]);
      expect(
        events.every((e) => e.chatId == '7' && e.turnId == _clientId),
        isTrue,
      );
      expect(events.every((e) => e.serverTurnId == 11), isTrue);
      expect(events.every((e) => e.acceptedUserMessageId == 'core:21'), isTrue);
      expect(events.first.messages.map((m) => m.id), ['core:21', 'core:22']);
      expect(events.last.messages.map((m) => m.id), ['core:21', 'core:22']);
      expect(events.first.messages.last.text, '🌸');
      expect(events.last.messages.last.text, 'Final');
      expect(events.first.isFinal, isFalse);
      expect(events.last.isFinal, isTrue);
      expect(events.last.proposals, isEmpty);
    },
  );

  test(
    'lost POST acknowledgement retries identical request and enqueues once',
    () async {
      final posts = <String>[];
      final enqueued = <String, Map<String, dynamic>>{};
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          posts.add(request.body);
          final data = jsonDecode(request.body) as Map<String, dynamic>;
          final key = data['client_id'] as String;
          final row = enqueued.putIfAbsent(key, () => _accepted());
          if (posts.length == 1) {
            throw http.ClientException('private transport diagnostic');
          }
          return _json(row, 202);
        }
        return _json(_status());
      });
      addTearDown(client.close);
      final event = await _send(_repository(client)).single;
      expect(posts, hasLength(2));
      expect(posts[0], posts[1]);
      expect(enqueued, hasLength(1));
      expect(event.messages.last.text, 'Final');
    },
  );

  test(
    'request timeout retries same client_id; repeated failures are typed and bounded',
    () async {
      final posts = <String>[];
      final client = MockClient((request) async {
        posts.add(request.body);
        await Future<void>.delayed(const Duration(milliseconds: 45));
        return _json(_accepted(), 202);
      });
      addTearDown(client.close);
      final repository = _repository(
        client,
        requestTimeout: const Duration(milliseconds: 5),
      );
      await expectLater(
        _send(repository).toList(),
        throwsA(
          _failure(
            ChatFailureKind.timeout,
          ).having((e) => e.canRetrySameRequest, 'same request only', true),
        ),
      );
      expect(posts, hasLength(2));
      expect(posts[0], posts[1]);
      await Future<void>.delayed(const Duration(milliseconds: 60));
    },
  );

  test('poll network error retries same scoped URL without new POST', () async {
    var posts = 0;
    final polls = <Uri>[];
    final client = MockClient((request) async {
      if (request.method == 'POST') {
        posts++;
        return _json(_accepted(), 202);
      }
      polls.add(request.url);
      if (polls.length == 1) throw http.ClientException('network failed');
      return _json(_status());
    });
    addTearDown(client.close);
    await _send(_repository(client)).single;
    expect(posts, 1);
    expect(polls, hasLength(2));
    expect(polls[0], polls[1]);
  });

  for (final state in ['complete', 'partial', 'failed', 'interrupted']) {
    test(
      'terminal $state is a complete snapshot, never an implicit retry',
      () async {
        var polls = 0;
        final client = MockClient((request) async {
          if (request.method == 'POST') {
            return _json(_accepted(state: state), 202);
          }
          polls++;
          return _json(_status(state: state, content: 'Existing result'));
        });
        addTearDown(client.close);
        final event = await _send(_repository(client)).single;
        expect(event.isFinal, isTrue);
        expect(event.state?.name, state);
        expect(event.messages.last.state.name, state);
        expect(polls, 1);
      },
    );
  }

  test(
    'foreign turn/chat/message binding is a protocol failure, no foreign content yielded',
    () async {
      final bad = [
        _status(chat: 8),
        _status(turn: 12),
        _status(user: 99),
        _status(assistant: 99),
        _status(messageId: 99),
        _status(mode: 'action'),
        _status(messageState: 'running'),
      ];
      for (final body in bad) {
        final client = MockClient(
          (request) async =>
              request.method == 'POST' ? _json(_accepted(), 202) : _json(body),
        );
        final repository = _repository(client);
        try {
          await expectLater(
            _send(repository).toList(),
            throwsA(_failure(ChatFailureKind.protocol)),
          );
        } finally {
          client.close();
        }
      }
    },
  );

  test(
    'pagination follows ascending server IDs and exclusive before cursor',
    () async {
      final calls = <Uri>[];
      final client = MockClient((request) async {
        calls.add(request.url);
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/chats/7/messages');
        expect(request.url.queryParameters['limit'], '2');
        return _json({
          'items': request.url.queryParameters['before'] == null
              ? [_row(21, role: 'user'), _row(22)]
              : [_row(20, state: 'interrupted')],
        });
      });
      addTearDown(client.close);
      final repository = _repository(client);
      final first = await repository.loadMessages(chatId: _chatId, limit: 2);
      expect(first.messages.map((m) => m.id), ['core:21', 'core:22']);
      expect(first.messages.first.role, MessageRole.user);
      expect(first.nextBefore, 21);
      final next = await repository.loadMessages(
        chatId: _chatId,
        limit: 2,
        before: first.nextBefore,
      );
      expect(calls.last.queryParameters['before'], '21');
      expect(next.messages.single.state, ChatDeliveryState.interrupted);
      expect(next.nextBefore, isNull);
    },
  );

  test(
    'pagination rejects foreign records, duplicated IDs and cursor violations',
    () async {
      final malformed = [
        [_row(20, chat: 8)],
        [_row(20), _row(20)],
        [_row(21)],
        [_row(20, role: 'system')],
      ];
      for (final items in malformed) {
        final client = MockClient((request) async => _json({'items': items}));
        try {
          await expectLater(
            _repository(
              client,
            ).loadMessages(chatId: _chatId, before: 21, limit: 2),
            throwsA(_failure(ChatFailureKind.protocol)),
          );
        } finally {
          client.close();
        }
      }
    },
  );

  test(
    'no request for other chats, missing token, invalid id or approval action',
    () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        throw StateError('unexpected network request');
      });
      addTearDown(client.close);
      final repository = _repository(client);
      await expectLater(
        _send(repository, chatId: '8').toList(),
        throwsA(_failure(ChatFailureKind.forbidden)),
      );
      await expectLater(
        repository.loadMessages(chatId: '8'),
        throwsA(_failure(ChatFailureKind.forbidden)),
      );
      await expectLater(
        _send(repository, clientId: 'short').toList(),
        throwsA(_failure(ChatFailureKind.invalidRequest)),
      );
      await expectLater(
        _send(repository, mode: ChatTurnMode.demoProposal).toList(),
        throwsA(_failure(ChatFailureKind.unsupported)),
      );
      await expectLater(
        _send(_repository(client, tokens: _Tokens(null))).toList(),
        throwsA(_failure(ChatFailureKind.unauthorized)),
      );
      await expectLater(
        _send(_repository(client, tokens: _Tokens('malformed token'))).toList(),
        throwsA(_failure(ChatFailureKind.unauthorized)),
      );
      await expectLater(
        repository.decide(
          proposal: const ChatProposal(
            id: 'foreign',
            chatId: '7',
            turnId: '11',
            messageId: '22',
            title: 'Action',
            details: 'Never auto-approved',
            isDemo: false,
          ),
          decision: ProposalDecision.approve,
        ),
        throwsA(_failure(ChatFailureKind.unsupported)),
      );
      expect(calls, 0);
    },
  );

  test('invalid origin and redirects fail closed', () async {
    final client = MockClient(
      (request) async => http.Response(
        '',
        302,
        headers: {'location': 'https://other.invalid'},
      ),
    );
    addTearDown(client.close);
    for (final origin in [
      'http://fixture.invalid',
      'http://127.0.0.1:8765',
      'https://fixture.invalid/v1',
      'https://fixture.invalid?token=forbidden',
      'https://owner:secret@fixture.invalid',
    ]) {
      expect(
        () => _repository(client, origin: Uri.parse(origin)),
        throwsA(_failure(ChatFailureKind.invalidRequest)),
      );
    }
    await expectLater(
      _send(_repository(client)).toList(),
      throwsA(_failure(ChatFailureKind.protocol)),
    );
  });

  test(
    'auth/conflict/429 errors are typed, preserve retry-after, never auto-retry',
    () async {
      for (final entry in {
        401: ChatFailureKind.unauthorized,
        403: ChatFailureKind.forbidden,
        404: ChatFailureKind.notFound,
        409: ChatFailureKind.conflict,
        429: ChatFailureKind.rateLimited,
      }.entries) {
        var calls = 0;
        final client = MockClient((request) async {
          calls++;
          return http.Response(
            '{"code":"private diagnostic"}',
            entry.key,
            headers: {'retry-after': '10'},
          );
        });
        try {
          await expectLater(
            _send(_repository(client)).toList(),
            throwsA(
              _failure(entry.value)
                  .having((e) => e.statusCode, 'status', entry.key)
                  .having(
                    (e) => e.retryAfter,
                    'retry after',
                    const Duration(seconds: 10),
                  ),
            ),
          );
          expect(calls, 1);
        } finally {
          client.close();
        }
      }
    },
  );

  test('malformed JSON never appears as a chat message', () async {
    final client = MockClient(
      (request) async => http.Response('not json', 202),
    );
    addTearDown(client.close);
    await expectLater(
      _send(_repository(client)).toList(),
      throwsA(_failure(ChatFailureKind.protocol)),
    );
  });

  test(
    'BLoC reconciles optimistic row to canonical server ids without duplication',
    () async {
      final ids = <String>[];
      var turn = 10;
      var user = 20;
      var assistant = 21;
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          final data = jsonDecode(request.body) as Map<String, dynamic>;
          ids.add(data['client_id'] as String);
          turn++;
          user += 2;
          assistant += 2;
          return _json(
            _accepted(turn: turn, user: user, assistant: assistant),
            202,
          );
        }
        return _json(_status(turn: turn, user: user, assistant: assistant));
      });
      addTearDown(client.close);
      final bloc = ChatBloc(_repository(client), chatId: _chatId);
      addTearDown(bloc.close);
      final first = bloc.stream.firstWhere(
        (s) => !s.isSending && s.messages.isNotEmpty,
      );
      bloc.add(const ChatSubmitted('first text'));
      expect((await first).messages.map((m) => m.id), ['core:22', 'core:23']);
      final next = bloc.stream.firstWhere(
        (s) => !s.isSending && s.messages.length == 4,
      );
      bloc.add(const ChatSubmitted('second text'));
      final finalState = await next;
      expect(finalState.messages.map((m) => m.id), [
        'core:22',
        'core:23',
        'core:24',
        'core:25',
      ]);
      expect(finalState.messages.map((m) => m.text), [
        'first text',
        'Final',
        'second text',
        'Final',
      ]);
      expect(finalState.outgoing.keys, ['core:22', 'core:24']);
      expect(
        finalState.outgoing.values.every(
          (v) => v.kind == OutgoingStatusKind.accepted && v.checkCount == 0,
        ),
        isTrue,
      );
      expect(ids, hasLength(2));
      expect(ids[0], isNot(ids[1]));
      expect(ids.every((id) => RegExp(r'^[0-9a-f]{32}$').hasMatch(id)), isTrue);
    },
  );

  test(
    'BLoC retains typed generation failure and terminal message state',
    () async {
      final client = MockClient(
        (request) async => request.method == 'POST'
            ? _json(_accepted(), 202)
            : _json(_status(state: 'failed', content: '')),
      );
      addTearDown(client.close);
      final bloc = ChatBloc(_repository(client), chatId: _chatId);
      addTearDown(bloc.close);
      final failure = bloc.stream.firstWhere((s) => !s.isSending && s.error);
      bloc.add(const ChatSubmitted('test'));
      final state = await failure;
      expect(state.failure?.kind, ChatFailureKind.generation);
      expect(state.messages.last.state, ChatDeliveryState.failed);
      expect(state.outgoing.values.single.kind, OutgoingStatusKind.accepted);
      expect(state.outgoing.values.single.checkCount, 0);
    },
  );

  test(
    'forward split-read race is re-polled without publishing mixed state',
    () async {
      var polls = 0;
      final client = MockClient((request) async {
        if (request.method == 'POST') return _json(_accepted(), 202);
        polls++;
        if (polls == 1) {
          return _json(
            _status(
              state: 'running',
              messageState: 'complete',
              content: 'mixed-state',
            ),
          );
        }
        return _json(_status(content: 'consistent'));
      });
      addTearDown(client.close);
      final event = await _send(_repository(client)).single;
      expect(event.messages.last.text, 'consistent');
      expect(polls, 2);
    },
  );

  test(
    'overall turn deadline bounds non-terminal polling, without a second enqueue',
    () async {
      var posts = 0;
      var polls = 0;
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          posts++;
          return _json(_accepted(), 202);
        }
        polls++;
        return _json(_status(state: 'running', content: ''));
      });
      addTearDown(client.close);
      await expectLater(
        _send(
          _repository(
            client,
            turnTimeout: const Duration(milliseconds: 35),
            retryDelay: const Duration(milliseconds: 5),
          ),
        ).toList(),
        throwsA(_failure(ChatFailureKind.timeout)),
      );
      expect(posts, 1);
      expect(polls, greaterThan(0));
      expect(polls, lessThan(20));
    },
  );

  test('real HTTP wire against isolated ephemeral loopback fixture', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final client = http.Client();
    addTearDown(() async {
      client.close();
      await server.close(force: true);
    });
    final received = <Map<String, dynamic>>[];
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      received.add({
        'method': request.method,
        'path': request.uri.path,
        'query': request.uri.queryParameters,
        'auth': request.headers.value(HttpHeaders.authorizationHeader),
        'body': body.isEmpty ? null : jsonDecode(body),
      });
      request.response.headers.contentType = ContentType.json;
      if (request.method == 'POST') {
        request.response.statusCode = 202;
        request.response.write(jsonEncode(_accepted()));
      } else {
        request.response.write(
          jsonEncode(_status(content: 'loopback fixture')),
        );
      }
      await request.response.close();
    });
    final repository = CoreHttpChatRepository(
      origin: Uri.parse('http://127.0.0.1:${server.port}'),
      authorizedChatId: 7,
      client: client,
      tokenProvider: _Tokens(),
      allowInsecureLoopbackForTests: true,
    );
    final event = await _send(repository).single;
    expect(event.messages.last.text, 'loopback fixture');
    expect(received, hasLength(2));
    expect(received.first['method'], 'POST');
    expect(received.first['path'], '/v1/chats/7/turns');
    expect(received.first['body'], {
      'client_id': _clientId,
      'text': 'Hello',
      'mode': 'normal',
    });
    expect(received.last['method'], 'GET');
    expect(received.last['path'], '/v1/chats/7/turns/11');
    expect(
      received.every((request) => request['auth'] == 'Bearer $_token'),
      isTrue,
    );
    expect(
      (received.last['query'] as Map<String, String>)['client_id'],
      _clientId,
    );
  });
}
