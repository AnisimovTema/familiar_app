import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:familiar/features/chat/domain/chat_repository.dart';
import 'package:familiar/features/mobile_scoped/data/mobile_scoped_http_repository.dart';
import 'package:familiar/features/mobile_scoped/domain/mobile_scoped_conversation_repository.dart';
import 'package:familiar/features/mobile_scoped/domain/mobile_scoped_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final readFixture =
    jsonDecode(File('test/fixtures/mobile_scoped_v0.1.json').readAsStringSync())
        as Map;
final textFixture =
    jsonDecode(File('test/fixtures/mobile_text_v0.2.json').readAsStringSync())
        as Map;
const enrollment = 'MOCK-ONE-TIME-ENROLLMENT';
const bearer = 'MOCK-SESSION-BEARER-NOT-VALID';
const chat = 17;
const chatPath = '/v1/mobile/chats/17/conversation';
const sendPath = '$chatPath/turns';

class _Vault implements MobileSessionBearerStore {
  String? value;
  @override
  String? read() => value;
  @override
  void replace(String bearer) => value = bearer;
  @override
  void clear() => value = null;
}

http.Response jsonResponse(
  Object data, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);
Map<String, dynamic> caps({bool converse = true, int id = chat}) => {
  ...Map<String, dynamic>.from(
    textFixture['capabilities'][converse ? 'converse' : 'read_only'] as Map,
  ),
  'chat_id': id,
};
Map<String, dynamic> snapshot(String variant, String id) => {
  ...Map<String, dynamic>.from(textFixture[variant]['body'] as Map),
  'client_id': id,
};
Map<String, dynamic> input(http.Request req) =>
    jsonDecode(req.body) as Map<String, dynamic>;
Matcher failure(ChatFailureKind kind) =>
    isA<ChatFailure>().having((e) => e.kind, 'kind', kind);
Matcher reason(ChatFailureKind kind, MobileConversationErrorCode code) =>
    isA<MobileConversationFailure>()
        .having((e) => e.kind, 'kind', kind)
        .having((e) => e.code, 'code', code);
Map<String, dynamic> get chatRow => {
  ...(readFixture['chats']['json']['items'][0] as Map<String, dynamic>),
  'id': chat,
};

http.Response baseline(http.Request req) {
  expect(req.url.query, isEmpty);
  expect(req.bodyBytes, isEmpty);
  final path = req.url.path;
  expect(
    req.headers['authorization'],
    'Bearer ${path.endsWith('/exchange') ? enrollment : bearer}',
  );
  switch (path) {
    case '/v1/mobile/session/exchange':
      expect(req.method, 'POST');
      return jsonResponse(readFixture['exchange']['response']['json']);
    case '/v1/mobile/session':
      expect(req.method, 'GET');
      return jsonResponse(readFixture['session']['json']);
    case '/v1/mobile/chats':
      expect(req.method, 'GET');
      return jsonResponse({
        'items': [chatRow],
      });
    case '/v1/mobile/session/revoke':
      expect(req.method, 'POST');
      return jsonResponse({'revoked': true});
    case chatPath:
      expect(req.method, 'GET');
      return jsonResponse(caps());
    default:
      fail('Unexpected fixture endpoint: $path');
  }
}

void main() {
  late MobileScopedHttpRepository repo;
  late _Vault vault;
  late DateTime clock;
  late List<http.Request> calls;
  setUp(() {
    clock = DateTime.fromMillisecondsSinceEpoch(1799999200 * 1000, isUtc: true);
    vault = _Vault();
    calls = [];
  });

  MobileScopedHttpRepository make([
    FutureOr<http.Response> Function(http.Request)? responder,
    bool enabled = true,
  ]) {
    final client = MockClient((req) async {
      calls.add(req);
      return responder == null ? baseline(req) : responder(req);
    });
    final result = MobileScopedHttpRepository(
      fixtureOrigin: Uri.parse('http://127.0.0.1:1234'),
      client: client,
      bearerStore: vault,
      clock: () => clock,
      enableMockConversationFixture: enabled,
      conversationTimeout: const Duration(milliseconds: 300),
    );
    addTearDown(() async {
      await result.dispose();
      client.close();
    });
    return result;
  }

  Future<void> paired({bool discover = true}) async {
    await repo.exchange(enrollment);
    await repo.listChats();
    if (discover) await repo.discoverConversation(chatId: chat);
  }

  void tick() => clock = clock.add(const Duration(seconds: 1));

  for (final mutation in [
    'actions',
    'duplicate',
    'unknown',
    'floatChat',
    'floatLimit',
  ]) {
    test(
      'capability rejects incorrect exact grant schema: $mutation',
      () async {
        final data = caps();
        switch (mutation) {
          case 'actions':
            data['actions_allowed'] = true;
          case 'duplicate':
            data['scopes'] = ['chat.read', 'chat.read'];
          case 'unknown':
            data['scopes'] = ['chat.read', 'owner'];
          case 'floatChat':
            data['chat_id'] = 17.0;
          case 'floatLimit':
            data['max_text_chars'] = 3000.0;
        }
        repo = make(
          (req) =>
              req.url.path == chatPath ? jsonResponse(data) : baseline(req),
        );
        await paired(discover: false);
        await expectLater(
          repo.discoverConversation(chatId: chat),
          throwsA(failure(ChatFailureKind.protocol)),
        );
        expect(repo.activeSession, isNull);
        expect(vault.value, isNull);
      },
    );
  }

  test('pending poll must preserve server-created timestamp', () async {
    var id = '';
    repo = make((req) {
      if (req.url.path == sendPath) {
        id = input(req)['client_id'] as String;
        return jsonResponse(snapshot('pending', id), status: 202);
      }
      if (req.url.path == '$sendPath/$id') {
        return jsonResponse({
          ...snapshot('complete', id),
          'created_at': 1798589999,
        });
      }
      return baseline(req);
    });
    await paired();
    final intent = repo.prepareTurn(chatId: chat, text: 'Hi');
    await repo.submitTurn(intent);
    tick();
    await expectLater(
      repo.pollTurn(intent),
      throwsA(failure(ChatFailureKind.protocol)),
    );
    expect(repo.activeSession, isNull);
    expect(vault.value, isNull);
  });

  test(
    'intent is unusable by another repository even with same mock device/session',
    () async {
      repo = make();
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: 'Hi');
      // Separate vault and opaque session lifetime. Even identical mock server
      // IDs cannot reattach a previously issued intent to a new adapter.
      final previous = repo;
      vault = _Vault();
      repo = make();
      await paired();
      await expectLater(
        repo.submitTurn(intent),
        throwsA(failure(ChatFailureKind.forbidden)),
      );
      expect(previous.activeSession, isNotNull);
    },
  );

  test(
    'rate limit and conflict codes are not converted into uncertain recovery',
    () async {
      var count = 0;
      repo = make((req) {
        if (req.url.path != sendPath) return baseline(req);
        count++;
        return count == 1
            ? jsonResponse(
                {'code': 'rate_limit'},
                status: 429,
                headers: {'retry-after': '10'},
              )
            : jsonResponse({'code': 'client_id_conflict'}, status: 409);
      });
      await paired();
      final first = repo.prepareTurn(chatId: chat, text: 'First');
      await expectLater(
        repo.submitTurn(first),
        throwsA(
          isA<MobileConversationFailure>()
              .having(
                (e) => e.code,
                'code',
                MobileConversationErrorCode.rateLimit,
              )
              .having(
                (e) => e.retryAfter,
                'Retry-After',
                const Duration(seconds: 10),
              ),
        ),
      );
      tick();
      await expectLater(
        repo.recoverUncertainDelivery(first),
        throwsA(failure(ChatFailureKind.conflict)),
      );
      final second = repo.prepareTurn(chatId: chat, text: 'Second');
      await expectLater(
        repo.submitTurn(second),
        throwsA(
          reason(
            ChatFailureKind.conflict,
            MobileConversationErrorCode.clientIdConflict,
          ),
        ),
      );
      expect(count, 2);
    },
  );

  test(
    'default read-only adapter does not expose converse endpoints',
    () async {
      repo = make(null, false);
      await paired(discover: false);
      await expectLater(
        repo.discoverConversation(chatId: chat),
        throwsA(failure(ChatFailureKind.unsupported)),
      );
      expect(
        () => repo.prepareTurn(chatId: chat, text: 'Hi'),
        throwsA(failure(ChatFailureKind.unsupported)),
      );
      expect(calls.length, 2);
    },
  );

  test(
    'read-only capability and foreign chat cannot prepare or send',
    () async {
      repo = make(
        (req) => req.url.path == chatPath
            ? jsonResponse(caps(converse: false))
            : baseline(req),
      );
      await paired(discover: false);
      await expectLater(
        repo.discoverConversation(chatId: 18),
        throwsA(failure(ChatFailureKind.notFound)),
      );
      final cap = await repo.discoverConversation(chatId: chat);
      expect(cap.canConverse, isFalse);
      expect(cap.actionsAllowed, isFalse);
      expect(
        () => repo.prepareTurn(chatId: chat, text: 'Hi'),
        throwsA(
          reason(
            ChatFailureKind.forbidden,
            MobileConversationErrorCode.converseNotGranted,
          ),
        ),
      );
      expect(calls.length, 3);
    },
  );

  test(
    'mock contract complete, exact UTF-8 bytes, high entropy ID, no approval or duplicate POST',
    () async {
      repo = make((req) {
        if (req.url.path == sendPath) {
          expect(req.method, 'POST');
          expect(req.url.query, isEmpty);
          expect(req.headers['authorization'], 'Bearer $bearer');
          expect(
            req.headers['content-type'],
            'application/json; charset=utf-8',
          );
          final data = input(req);
          expect(data.keys.toSet(), {'client_id', 'text'});
          expect(data['text'], '  Да 🔮\napprove  ');
          expect(data['client_id'], matches(RegExp(r'^[a-f0-9]{32}$')));
          return jsonResponse(
            snapshot('complete', data['client_id'] as String),
          );
        }
        return baseline(req);
      });
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: '  Да 🔮\napprove  ');
      final next = repo.prepareTurn(chatId: chat, text: 'same');
      expect(intent.clientId, isNot(next.clientId));
      final forged = MobileTextTurnIntent(
        chatId: chat,
        clientId: intent.clientId,
        text: intent.text,
      );
      await expectLater(
        repo.submitTurn(forged),
        throwsA(failure(ChatFailureKind.forbidden)),
      );
      final result = await repo.submitTurn(intent);
      expect(result.clientId, intent.clientId);
      expect(result.state, MobileTextTurnState.completed);
      expect(result.mock, isTrue);
      expect(result.actionsAllowed, isFalse);
      expect(result.reply, contains('No actions were executed'));
      await expectLater(
        repo.submitTurn(intent),
        throwsA(failure(ChatFailureKind.conflict)),
      );
      await expectLater(
        repo.recoverUncertainDelivery(intent),
        throwsA(failure(ChatFailureKind.conflict)),
      );
      await expectLater(
        repo.pollTurn(intent),
        throwsA(failure(ChatFailureKind.conflict)),
      );
      expect(calls.length, 4);
    },
  );

  test('input constraints nonblank Unicode scalar, NUL, body bound', () async {
    repo = make();
    await paired();
    for (final value in [
      '  ',
      'x\u0000y',
      String.fromCharCode(0xD800),
      'a' * 3001,
      '\n' * 2999 + 'x',
    ]) {
      if (value == '\n' * 2999 + 'x') {
        continue; // This valid bounded string is accepted by contract.
      }
      expect(
        () => repo.prepareTurn(chatId: chat, text: value),
        throwsA(failure(ChatFailureKind.invalidRequest)),
      );
    }
    expect(
      () => repo.prepareTurn(chatId: chat, text: '\u0001' * 3000),
      throwsA(failure(ChatFailureKind.invalidRequest)),
    );
    expect(
      repo.prepareTurn(chatId: chat, text: '🔮' * 3000).clientId.length,
      32,
    );
    expect(calls.length, 3);
  });

  test(
    'pending 202 to completed 200 only by conservative explicit poll',
    () async {
      var id = '';
      repo = make((req) {
        if (req.url.path == sendPath) {
          id = input(req)['client_id'] as String;
          return jsonResponse(snapshot('pending', id), status: 202);
        }
        if (req.url.path == '$sendPath/$id') {
          expect(req.method, 'GET');
          expect(req.bodyBytes, isEmpty);
          expect(req.url.query, isEmpty);
          return jsonResponse(snapshot('complete', id));
        }
        return baseline(req);
      });
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: 'Hello');
      final pending = await repo.submitTurn(intent);
      expect(pending.state, MobileTextTurnState.pending);
      expect(pending.finishedAt, isNull);
      expect(pending.reply, isNull);
      await expectLater(
        repo.pollTurn(intent),
        throwsA(failure(ChatFailureKind.rateLimited)),
      );
      expect(calls.length, 4);
      tick();
      expect(
        (await repo.pollTurn(intent)).state,
        MobileTextTurnState.completed,
      );
      expect(calls.length, 5);
    },
  );

  test('terminal failed snapshot typed, never automatically repeats', () async {
    repo = make(
      (req) => req.url.path == sendPath
          ? jsonResponse(snapshot('failed', input(req)['client_id'] as String))
          : baseline(req),
    );
    await paired();
    final intent = repo.prepareTurn(chatId: chat, text: 'Hello');
    final result = await repo.submitTurn(intent);
    expect(result.state, MobileTextTurnState.failed);
    expect(result.error, MobileTextTurnError.timeout);
    expect(result.reply, isNull);
    await expectLater(
      repo.recoverUncertainDelivery(intent),
      throwsA(failure(ChatFailureKind.conflict)),
    );
    expect(calls.length, 4);
  });

  test(
    'ambiguous timeout retains immutable request; only intentional same-key recovery',
    () async {
      final stalled = Completer<http.Response>();
      final sent = <List<int>>[];
      repo = make((req) {
        if (req.url.path == sendPath) {
          sent.add(req.bodyBytes);
          if (sent.length == 1) return stalled.future;
          return jsonResponse(
            snapshot('complete', input(req)['client_id'] as String),
          );
        }
        return baseline(req);
      });
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: 'Exactly this ');
      await expectLater(
        repo.submitTurn(intent),
        throwsA(failure(ChatFailureKind.timeout)),
      );
      expect(sent.length, 1);
      await expectLater(
        repo.submitTurn(intent),
        throwsA(failure(ChatFailureKind.conflict)),
      );
      tick();
      expect((await repo.recoverUncertainDelivery(intent)).terminal, isTrue);
      expect(sent.length, 2);
      expect(sent[1], sent[0]);
      stalled.complete(jsonResponse(snapshot('complete', intent.clientId)));
      await Future<void>.delayed(Duration.zero);
      await expectLater(
        repo.recoverUncertainDelivery(intent),
        throwsA(failure(ChatFailureKind.conflict)),
      );
      expect(sent.length, 2);
    },
  );

  test(
    'uncertain GET 404 requires list and capability refresh before same intent recovery',
    () async {
      var posts = 0;
      repo = make((req) {
        if (req.url.path == sendPath) {
          if (++posts == 1) {
            throw http.ClientException('sensitive raw network detail');
          }
          return jsonResponse(
            snapshot('complete', input(req)['client_id'] as String),
          );
        }
        if (req.url.path.startsWith('$sendPath/')) {
          return jsonResponse({'code': 'not_found'}, status: 404);
        }
        return baseline(req);
      });
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: 'Hello');
      await expectLater(
        repo.submitTurn(intent),
        throwsA(failure(ChatFailureKind.network)),
      );
      tick();
      await expectLater(
        repo.pollTurn(intent),
        throwsA(
          reason(
            ChatFailureKind.notFound,
            MobileConversationErrorCode.notFound,
          ),
        ),
      );
      tick();
      await expectLater(
        repo.recoverUncertainDelivery(intent),
        throwsA(failure(ChatFailureKind.notFound)),
      );
      await repo.listChats();
      await repo.discoverConversation(chatId: chat);
      expect((await repo.recoverUncertainDelivery(intent)).terminal, isTrue);
      expect(posts, 2);
    },
  );

  for (final mutation in [
    'foreignChat',
    'floatChat',
    'foreignClient',
    'actions',
    'nonMock',
    'extra',
    'pending200',
    'complete202',
    'partial',
    'pendingText',
    'failedReply',
    'badTime',
    'unknownError',
  ]) {
    test('reject corrupt conversation snapshot: $mutation', () async {
      repo = make((req) {
        if (req.url.path != sendPath) return baseline(req);
        final id = input(req)['client_id'] as String;
        var state = 'complete';
        var status = 200;
        if (mutation == 'pending200' || mutation == 'pendingText') {
          state = 'pending';
        }
        if (mutation == 'pendingText' || mutation == 'complete202') {
          status = 202;
        }
        if (mutation == 'failedReply' || mutation == 'unknownError') {
          state = 'failed';
        }
        final data = snapshot(state, id);
        switch (mutation) {
          case 'foreignChat':
            data['chat_id'] = 18;
          case 'floatChat':
            data['chat_id'] = 17.0;
          case 'foreignClient':
            data['client_id'] = 'different-client-id';
          case 'actions':
            data['actions_allowed'] = true;
          case 'nonMock':
            data['mock'] = false;
          case 'extra':
            data['device_id'] = 'untrusted-extra-field';
          case 'partial':
            data['state'] = 'partial';
          case 'pendingText':
            data['reply'] = 'speculative';
          case 'failedReply':
            data['reply'] = 'forbidden';
          case 'badTime':
            data['finished_at'] = 1;
          case 'unknownError':
            data['error'] = 'authorization_lost';
        }
        return jsonResponse(data, status: status);
      });
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: 'Hello');
      await expectLater(
        repo.submitTurn(intent),
        throwsA(failure(ChatFailureKind.protocol)),
      );
      expect(repo.activeSession, isNull);
      expect(vault.value, isNull);
    });
  }

  for (final statusCode in [401, 403, 409, 429, 503]) {
    test('typed HTTP $statusCode and no silent retry', () async {
      final code = switch (statusCode) {
        401 => 'unauthorized',
        403 => 'converse_not_granted',
        409 => 'conversation_busy',
        429 => 'turn_quota',
        _ => 'auth_unavailable',
      };
      final kind = switch (statusCode) {
        401 => ChatFailureKind.unauthorized,
        403 => ChatFailureKind.forbidden,
        409 => ChatFailureKind.conflict,
        429 => ChatFailureKind.rateLimited,
        _ => ChatFailureKind.unavailable,
      };
      final reasonCode = switch (statusCode) {
        401 => MobileConversationErrorCode.unauthorized,
        403 => MobileConversationErrorCode.converseNotGranted,
        409 => MobileConversationErrorCode.conversationBusy,
        429 => MobileConversationErrorCode.turnQuota,
        _ => MobileConversationErrorCode.authUnavailable,
      };
      repo = make(
        (req) => req.url.path == sendPath
            ? jsonResponse(
                {'code': code},
                status: statusCode,
                headers: {'retry-after': '10'},
              )
            : baseline(req),
      );
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: 'Hello');
      await expectLater(
        repo.submitTurn(intent),
        throwsA(reason(kind, reasonCode)),
      );
      expect(calls.length, 4);
      if (statusCode == 401) expect(repo.activeSession, isNull);
      if (statusCode == 403) {
        expect(repo.activeSession, isNotNull);
        expect(
          () => repo.prepareTurn(chatId: chat, text: 'Again'),
          throwsA(failure(ChatFailureKind.forbidden)),
        );
        expect((await repo.listChats()).single.id, chat);
      }
      if (statusCode == 409 || statusCode == 429) {
        tick();
        await expectLater(
          repo.recoverUncertainDelivery(intent),
          throwsA(failure(ChatFailureKind.conflict)),
        );
        expect(calls.length, 4);
      }
    });
  }

  test(
    'revocation while reply in flight clears session and drops response',
    () async {
      final entered = Completer<void>(), stalled = Completer<http.Response>();
      repo = make((req) {
        if (req.url.path == sendPath) {
          entered.complete();
          return stalled.future;
        }
        return baseline(req);
      });
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: 'Hello');
      final future = expectLater(
        repo.submitTurn(intent),
        throwsA(failure(ChatFailureKind.unauthorized)),
      );
      await entered.future;
      await repo.revoke();
      stalled.complete(jsonResponse(snapshot('complete', intent.clientId)));
      await future;
      expect(vault.value, isNull);
      expect(repo.activeSession, isNull);
      await expectLater(
        repo.pollTurn(intent),
        throwsA(failure(ChatFailureKind.unauthorized)),
      );
    },
  );

  test(
    'expiry while reply in flight drops response and clears token',
    () async {
      final entered = Completer<void>(), stalled = Completer<http.Response>();
      repo = make((req) {
        if (req.url.path == sendPath) {
          entered.complete();
          return stalled.future;
        }
        return baseline(req);
      });
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: 'Hello');
      final future = expectLater(
        repo.submitTurn(intent),
        throwsA(failure(ChatFailureKind.unauthorized)),
      );
      await entered.future;
      clock = DateTime.fromMillisecondsSinceEpoch(
        1800000000 * 1000,
        isUtc: true,
      );
      stalled.complete(jsonResponse(snapshot('complete', intent.clientId)));
      await future;
      expect(vault.value, isNull);
    },
  );

  test(
    'refreshed read grant or session generation does not permit stale intent',
    () async {
      var listCount = 0;
      repo = make((req) {
        if (req.url.path == '/v1/mobile/chats' && listCount++ > 0) {
          return jsonResponse({'items': []});
        }
        return baseline(req);
      });
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: 'Hello');
      await repo.listChats();
      await expectLater(
        repo.submitTurn(intent),
        throwsA(failure(ChatFailureKind.notFound)),
      );
      expect(calls.length, 4);
      repo.clearLocalSession();
      await expectLater(
        repo.recoverUncertainDelivery(intent),
        throwsA(failure(ChatFailureKind.unauthorized)),
      );
    },
  );

  test(
    'ephemeral local HTTP fixture exact capability, POST body, explicit GET and revoke',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      var id = '';
      final received = <String>[];
      final sub = server.listen((req) async {
        final path = req.uri.path;
        received.add('${req.method} $path');
        final bytes = await req.fold<List<int>>(
          [],
          (all, chunk) => all..addAll(chunk),
        );
        expect(req.uri.query, isEmpty);
        expect(
          req.headers.value('authorization'),
          'Bearer ${path.endsWith('/exchange') ? enrollment : bearer}',
        );
        expect(req.headers.value('transfer-encoding'), isNull);
        req.response.headers.contentType = ContentType.json;
        if (path == sendPath) {
          expect(req.method, 'POST');
          expect(req.headers.contentLength, bytes.length);
          expect(req.headers.contentType!.mimeType, 'application/json');
          final data = jsonDecode(utf8.decode(bytes)) as Map;
          expect(data.keys.toSet(), {'client_id', 'text'});
          expect(data['text'], 'Hello 🔮');
          id = data['client_id'] as String;
          req.response.statusCode = 202;
          req.response.write(jsonEncode(snapshot('pending', id)));
        } else {
          expect(bytes, isEmpty);
          final data = switch (path) {
            '/v1/mobile/session/exchange' =>
              readFixture['exchange']['response']['json'],
            '/v1/mobile/chats' => {
              'items': [chatRow],
            },
            chatPath => caps(),
            '/v1/mobile/session/revoke' => {'revoked': true},
            _ when path == '$sendPath/$id' => snapshot('complete', id),
            _ => fail('Unexpected wire path'),
          };
          req.response.write(jsonEncode(data));
        }
        await req.response.close();
      });
      final client = http.Client();
      addTearDown(() async {
        await repo.dispose();
        client.close();
        await sub.cancel();
        await server.close(force: true);
      });
      repo = MobileScopedHttpRepository(
        fixtureOrigin: Uri.parse('http://127.0.0.1:${server.port}'),
        client: client,
        bearerStore: vault,
        clock: () => clock,
        enableMockConversationFixture: true,
      );
      await paired();
      final intent = repo.prepareTurn(chatId: chat, text: 'Hello 🔮');
      expect(
        (await repo.submitTurn(intent)).state,
        MobileTextTurnState.pending,
      );
      tick();
      expect((await repo.pollTurn(intent)).terminal, isTrue);
      await repo.revoke();
      expect(received, [
        'POST /v1/mobile/session/exchange',
        'GET /v1/mobile/chats',
        'GET $chatPath',
        'POST $sendPath',
        'GET $sendPath/$id',
        'POST /v1/mobile/session/revoke',
      ]);
    },
  );
}
