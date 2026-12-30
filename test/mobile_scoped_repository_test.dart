import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:familiar/features/chat/domain/chat_repository.dart';
import 'package:familiar/features/mobile_scoped/data/mobile_scoped_http_repository.dart';
import 'package:familiar/features/mobile_scoped/domain/mobile_scoped_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const enroll = 'MOCK-ONE-TIME-ENROLLMENT';
const session = 'MOCK-SESSION-BEARER-NOT-VALID';
final fixture =
    jsonDecode(File('test/fixtures/mobile_scoped_v0.1.json').readAsStringSync())
        as Map<String, dynamic>;
Map<String, dynamic> body(String key) => Map<String, dynamic>.from(
  key == 'exchange'
      ? fixture[key]['response']['json'] as Map
      : fixture[key]['json'] as Map,
);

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
  Object body, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json', ...headers},
);

TypeMatcher<ChatFailure> failure(ChatFailureKind kind) =>
    isA<ChatFailure>().having((e) => e.kind, 'kind', kind);

DateTime now = DateTime.fromMillisecondsSinceEpoch(
  1799999200 * 1000,
  isUtc: true,
);

http.Response defaultResponse(http.Request req) {
  expect(req.url.path, startsWith('/v1/mobile/'));
  expect(req.bodyBytes, isEmpty);
  final path = req.url.path;
  expect(
    req.headers['authorization'],
    'Bearer ${path.endsWith('/exchange') ? enroll : session}',
  );
  switch (path) {
    case '/v1/mobile/session/exchange':
      expect(req.method, 'POST');
      return jsonResponse(body('exchange'));
    case '/v1/mobile/session':
      expect(req.method, 'GET');
      return jsonResponse(body('session'));
    case '/v1/mobile/chats':
      expect(req.method, 'GET');
      return jsonResponse(body('chats'));
    case '/v1/mobile/chats/42/messages':
      expect(req.method, 'GET');
      return jsonResponse(body('messages'));
    case '/v1/mobile/session/revoke':
      expect(req.method, 'POST');
      return jsonResponse(body('revoke'));
    default:
      fail('Unexpected endpoint');
  }
}

void main() {
  late _Vault vault;
  late MobileScopedHttpRepository repo;
  late List<http.Request> calls;
  late DateTime clock;
  MobileScopedHttpRepository create([
    FutureOr<http.Response> Function(http.Request)? handler,
  ]) {
    final client = MockClient((req) async {
      calls.add(req);
      return handler == null ? defaultResponse(req) : handler(req);
    });
    addTearDown(client.close);
    return MobileScopedHttpRepository(
      fixtureOrigin: Uri.parse('http://127.0.0.1:1234'),
      client: client,
      bearerStore: vault,
      clock: () => clock,
      requestTimeout: const Duration(milliseconds: 500),
    );
  }

  Future<void> paired() async {
    await repo.exchange(enroll);
    await repo.listChats();
  }

  setUp(() {
    vault = _Vault();
    calls = [];
    clock = now;
  });
  tearDown(() async {
    await repo.dispose();
  });

  test(
    'non-loopback, credentials in origin, or URL path cannot configure adapter',
    () {
      repo = create();
      final client = MockClient((_) async => fail('Unexpected HTTP'));
      addTearDown(client.close);
      for (final origin in [
        'http://localhost:42',
        'https://127.0.0.1:42',
        'http://192.0.2.1:42',
        'http://test@127.0.0.1:42',
        'http://127.0.0.1:42/v1',
        'http://127.0.0.1:42?token=bad',
      ]) {
        expect(
          () => MobileScopedHttpRepository(
            fixtureOrigin: Uri.parse(origin),
            client: client,
            bearerStore: _Vault(),
          ),
          throwsA(failure(ChatFailureKind.invalidRequest)),
        );
      }
    },
  );

  test(
    'exchange rejects namespace and excessive expiry before credential storage',
    () async {
      var count = 0;
      repo = create((_) {
        count++;
        return jsonResponse({
          ...body('exchange'),
          if (count == 1) 'scope': 'owner',
          if (count == 2) 'expires_at': 1800001000,
        });
      });
      for (var i = 0; i < 2; i++) {
        await expectLater(
          repo.exchange(enroll),
          throwsA(failure(ChatFailureKind.protocol)),
        );
        expect(vault.value, isNull);
        expect(repo.activeSession, isNull);
      }
      expect(calls.length, 2);
    },
  );

  test(
    'fixture contract, read only scope, pagination, revoke and no token in descriptor',
    () async {
      repo = create();
      final descriptor = await repo.exchange(enroll);
      expect(descriptor.actorId, 'owner-local');
      expect(descriptor.sessionId, 'mock-session');
      expect(descriptor.chatCount, isNull);
      expect(descriptor.toString(), isNot(contains(session)));
      expect(vault.value, session);
      expect(await repo.verifySession(), isNotNull);
      expect(repo.activeSession!.chatCount, 1);
      await expectLater(
        repo.loadMessages(chatId: 42),
        throwsA(failure(ChatFailureKind.notFound)),
      );
      final chats = await repo.listChats();
      expect(chats.single.id, 42);
      final page = await repo.loadMessages(chatId: 42, limit: 2, before: 101);
      expect(page.items.map((row) => row.id), [99, 100]);
      expect(page.items.last.role, MessageRole.assistant);
      expect(page.nextBefore, 99);
      expect(calls.last.url.queryParameters, {'limit': '2', 'before': '101'});
      final invalid = repo.invalidations.first;
      await repo.revoke();
      await invalid;
      expect(vault.value, isNull);
      expect(repo.activeSession, isNull);
      await expectLater(
        repo.listChats(),
        throwsA(failure(ChatFailureKind.unauthorized)),
      );
      expect(calls.length, 5);
    },
  );

  test(
    'rejects foreign chat, malformed ids and pagination locally without requests',
    () async {
      repo = create();
      await paired();
      for (final id in [41, 43]) {
        await expectLater(
          repo.loadMessages(chatId: id),
          throwsA(failure(ChatFailureKind.notFound)),
        );
      }
      await expectLater(
        repo.loadMessages(chatId: 42, limit: 101),
        throwsA(failure(ChatFailureKind.invalidRequest)),
      );
      await expectLater(
        repo.loadMessages(chatId: 42, before: 0),
        throwsA(failure(ChatFailureKind.invalidRequest)),
      );
      expect(calls.length, 2);
    },
  );

  for (final status in [401, 403, 404, 429, 503]) {
    test('HTTP $status typed, no raw secret, no retries', () async {
      repo = create((req) {
        if (req.url.path.endsWith('/messages')) {
          return jsonResponse(
            {'raw': session},
            status: status,
            headers: {'retry-after': '10'},
          );
        }
        return defaultResponse(req);
      });
      await paired();
      final kind = switch (status) {
        401 => ChatFailureKind.unauthorized,
        403 => ChatFailureKind.forbidden,
        404 => ChatFailureKind.notFound,
        429 => ChatFailureKind.rateLimited,
        _ => ChatFailureKind.unavailable,
      };
      await expectLater(
        repo.loadMessages(chatId: 42),
        throwsA(
          failure(
            kind,
          ).having((e) => e.toString(), 'sanitized', isNot(contains(session))),
        ),
      );
      expect(calls.length, 3);
      if (status == 401 || status == 403) {
        expect(repo.activeSession, isNull);
        expect(vault.value, isNull);
      } else {
        expect(repo.activeSession, isNotNull);
      }
      if (status == 404) {
        await expectLater(
          repo.loadMessages(chatId: 42),
          throwsA(failure(ChatFailureKind.notFound)),
        );
        expect(calls.length, 3);
      }
    });
  }

  test('rate limit honors bounded explicit delay', () async {
    repo = create(
      (req) => req.url.path.endsWith('/exchange')
          ? defaultResponse(req)
          : jsonResponse({}, status: 429, headers: {'retry-after': '10'}),
    );
    await repo.exchange(enroll);
    await expectLater(
      repo.listChats(),
      throwsA(
        isA<ChatFailure>().having(
          (e) => e.retryAfter,
          'delay',
          const Duration(seconds: 10),
        ),
      ),
    );
    expect(calls.length, 2);
  });

  for (final variant in ['foreign', 'duplicate', 'order', 'cursor', 'extra']) {
    test('rejects entire corrupt message page: $variant', () async {
      repo = create((req) {
        if (!req.url.path.endsWith('/messages')) return defaultResponse(req);
        final rows = (body('messages')['items'] as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        switch (variant) {
          case 'foreign':
            rows.last['chat_id'] = 43;
          case 'duplicate':
            rows.last['id'] = 99;
          case 'order':
            rows.first['id'] = 101;
          case 'cursor':
            rows.last['id'] = 101;
          case 'extra':
            rows.last['proposal_id'] = 'unexpected';
        }
        return jsonResponse({'items': rows});
      });
      await paired();
      await expectLater(
        repo.loadMessages(chatId: 42, before: 101),
        throwsA(failure(ChatFailureKind.protocol)),
      );
      expect(repo.activeSession, isNull);
      expect(vault.value, isNull);
    });
  }

  test('expires while idle, no further requests', () async {
    repo = create();
    await paired();
    clock = DateTime.fromMillisecondsSinceEpoch(1800000000 * 1000, isUtc: true);
    expect(repo.activeSession, isNull);
    expect(vault.value, isNull);
    await expectLater(
      repo.listChats(),
      throwsA(failure(ChatFailureKind.unauthorized)),
    );
    expect(calls.length, 2);
  });

  test('wrong session identity invalidates', () async {
    repo = create(
      (req) => req.url.path.endsWith('/session')
          ? jsonResponse({...body('session'), 'device_id': 'foreign'})
          : defaultResponse(req),
    );
    await paired();
    await expectLater(
      repo.verifySession(),
      throwsA(failure(ChatFailureKind.protocol)),
    );
    expect(repo.activeSession, isNull);
    expect(vault.value, isNull);
  });

  test(
    'grant list refresh clears removed chat; no later history request',
    () async {
      var lists = 0;
      repo = create(
        (req) => req.url.path.endsWith('/chats') && lists++ > 0
            ? jsonResponse({'items': []})
            : defaultResponse(req),
      );
      await paired();
      final invalidated = repo.invalidations.first;
      expect(await repo.listChats(), isEmpty);
      await invalidated;
      await expectLater(
        repo.loadMessages(chatId: 42),
        throwsA(failure(ChatFailureKind.notFound)),
      );
      expect(calls.length, 3);
    },
  );

  test('revocation invalidates before in-flight history returns', () async {
    final entered = Completer<void>();
    final delayed = Completer<http.Response>();
    repo = create((req) {
      if (req.url.path.endsWith('/messages')) {
        entered.complete();
        return delayed.future;
      }
      return defaultResponse(req);
    });
    await paired();
    final pending = expectLater(
      repo.loadMessages(chatId: 42),
      throwsA(failure(ChatFailureKind.unauthorized)),
    );
    await entered.future;
    await repo.revoke();
    expect(repo.activeSession, isNull);
    delayed.complete(jsonResponse(body('messages')));
    await pending;
    expect(vault.value, isNull);
  });

  test('failed revoke does not restore session or retry', () async {
    repo = create(
      (req) => req.url.path.endsWith('/revoke')
          ? jsonResponse({}, status: 503)
          : defaultResponse(req),
    );
    await paired();
    await expectLater(
      repo.revoke(),
      throwsA(failure(ChatFailureKind.unavailable)),
    );
    expect(repo.activeSession, isNull);
    expect(vault.value, isNull);
    expect(calls.length, 3);
  });

  test(
    'invalid enrollment and stale exchange never installs credentials',
    () async {
      repo = create(
        (req) => jsonResponse({...body('exchange'), 'expires_at': 1}),
      );
      await expectLater(
        repo.exchange('bad header\r\n'),
        throwsA(failure(ChatFailureKind.invalidRequest)),
      );
      expect(calls, isEmpty);
      await expectLater(
        repo.exchange(enroll),
        throwsA(failure(ChatFailureKind.unauthorized)),
      );
      expect(vault.value, isNull);
      expect(calls.length, 1);
    },
  );

  test('ambiguous exchange timeout does not retry and no session', () async {
    final delayed = Completer<http.Response>();
    repo = create((req) => delayed.future);
    await expectLater(
      repo.exchange(enroll),
      throwsA(
        isA<ChatFailure>()
            .having((e) => e.kind, 'kind', ChatFailureKind.timeout)
            .having((e) => e.canRetrySameRequest, 'retry', false),
      ),
    );
    expect(calls.length, 1);
    delayed.complete(jsonResponse(body('exchange')));
    await Future<void>.delayed(Duration.zero);
    expect(vault.value, isNull);
  });

  test(
    'actual ephemeral loopback wire fixture; no body and no redirect',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final received = <String>[];
      final requests = server.listen((req) async {
        final bytes = await req.fold<List<int>>(
          [],
          (all, chunk) => all..addAll(chunk),
        );
        expect(bytes, isEmpty);
        final path = req.uri.path;
        received.add('${req.method} $path');
        expect(
          req.headers.value('authorization'),
          'Bearer ${path.endsWith('/exchange') ? enroll : session}',
        );
        expect(req.headers.value('transfer-encoding'), isNull);
        req.response.headers.contentType = ContentType.json;
        if (path.endsWith('/exchange')) {
          req.response.write(jsonEncode(body('exchange')));
        } else if (path.endsWith('/chats')) {
          req.response.write(jsonEncode(body('chats')));
        } else if (path.endsWith('/messages')) {
          expect(req.uri.queryParameters, {'before': '101', 'limit': '2'});
          req.response.write(jsonEncode(body('messages')));
        } else if (path.endsWith('/session')) {
          req.response.statusCode = 307;
          req.response.headers.set(
            'location',
            'http://127.0.0.1:${server.port}/leak',
          );
        } else {
          fail('Unexpected wire request');
        }
        await req.response.close();
      });
      addTearDown(() async {
        await requests.cancel();
        await server.close(force: true);
      });
      final client = http.Client();
      addTearDown(client.close);
      repo = MobileScopedHttpRepository(
        fixtureOrigin: Uri.parse('http://127.0.0.1:${server.port}'),
        client: client,
        bearerStore: vault,
        clock: () => clock,
      );
      await paired();
      expect(
        (await repo.loadMessages(chatId: 42, before: 101, limit: 2)).nextBefore,
        99,
      );
      await expectLater(
        repo.verifySession(),
        throwsA(failure(ChatFailureKind.protocol)),
      );
      expect(repo.activeSession, isNull);
      expect(received, [
        'POST /v1/mobile/session/exchange',
        'GET /v1/mobile/chats',
        'GET /v1/mobile/chats/42/messages',
        'GET /v1/mobile/session',
      ]);
    },
  );
}
