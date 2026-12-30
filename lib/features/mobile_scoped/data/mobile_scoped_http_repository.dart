import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../chat/domain/chat_repository.dart';
import '../../chat/domain/chat_client_id.dart';
import '../domain/mobile_scoped_conversation_repository.dart';
import '../domain/mobile_scoped_repository.dart';

part 'mobile_scoped_conversation_transport.dart';

/// RC8 experimental loopback-only fixture adapter. Read-only unless the
/// separate mock text capability is explicitly opted in. Not wired to Familiar.
/// Client and bearer store are owned by the caller; no retries of enrollment
/// or revoke, no production host, no fallback to legacy API.
class MobileScopedHttpRepository
    implements MobileScopedReadRepository, MobileScopedConversationRepository {
  MobileScopedHttpRepository({
    required Uri fixtureOrigin,
    required http.Client client,
    required MobileSessionBearerStore bearerStore,
    DateTime Function()? clock,
    this.requestTimeout = const Duration(seconds: 10),
    this.enableMockConversationFixture = false,
    this.conversationTimeout = const Duration(seconds: 35),
  }) : _origin = fixtureOrigin,
       _client = client,
       _bearerStore = bearerStore,
       _clock = clock ?? DateTime.now {
    if (!fixtureOrigin.hasAuthority ||
        !const ['127.0.0.1', '::1'].contains(fixtureOrigin.host) ||
        fixtureOrigin.scheme != 'http' ||
        fixtureOrigin.userInfo.isNotEmpty ||
        fixtureOrigin.hasQuery ||
        fixtureOrigin.hasFragment ||
        (fixtureOrigin.path.isNotEmpty && fixtureOrigin.path != '/') ||
        requestTimeout <= Duration.zero ||
        conversationTimeout <= Duration.zero ||
        conversationTimeout > const Duration(seconds: 40)) {
      throw const ChatFailure(ChatFailureKind.invalidRequest);
    }
    try {
      _bearerStore.clear();
    } catch (_) {
      throw const ChatFailure(ChatFailureKind.unauthorized);
    }
  }

  final Uri _origin;
  final http.Client _client;
  final MobileSessionBearerStore _bearerStore;
  final DateTime Function() _clock;
  final Duration requestTimeout;
  final Duration conversationTimeout;
  final bool enableMockConversationFixture;
  final _conversation = _MobileConversationLedger();
  final _invalidations = StreamController<void>.broadcast();
  final _grants = <int>{};
  final _aborts = <Completer<void>>{};
  MobileSession? _session;
  Timer? _expiryTimer;
  int _epoch = 0;
  bool _busy = false;
  bool _revoking = false;
  bool _disposed = false;
  static const _maxId = 9007199254740991;
  static const _maxBytes = 8 * 1024 * 1024;
  static final _bearerPattern = RegExp(r'^[A-Za-z0-9._~+/-]+=*$');
  static final _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$');

  @override
  MobileSession? get activeSession {
    final session = _session;
    if (session != null && !_clock().isBefore(session.expiresAt)) {
      clearLocalSession();
    }
    return _session;
  }

  @override
  Stream<void> get invalidations => _invalidations.stream;

  @override
  void clearLocalSession() {
    _epoch++;
    _session = null;
    _grants.clear();
    _conversation.clear();
    _expiryTimer?.cancel();
    _expiryTimer = null;
    for (final abort in _aborts.toList()) {
      if (!abort.isCompleted) abort.complete();
    }
    try {
      _bearerStore.clear();
    } catch (_) {
      // The descriptor and grants are already gone; fail closed.
      throw const ChatFailure(ChatFailureKind.unauthorized);
    } finally {
      if (!_disposed) _invalidations.add(null);
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    try {
      clearLocalSession();
    } finally {
      _disposed = true;
      await _invalidations.close();
    }
  }

  void _requireIdle() {
    if (_disposed || _busy || _revoking) {
      throw const ChatFailure(ChatFailureKind.conflict);
    }
  }

  void _requireEpoch(int epoch) {
    if (_epoch != epoch || _disposed) {
      throw const ChatFailure(ChatFailureKind.unauthorized);
    }
  }

  MobileSession _requireSession() {
    final session = activeSession;
    if (session == null) {
      throw const ChatFailure(ChatFailureKind.unauthorized);
    }
    return session;
  }

  String _sessionBearer() {
    _requireSession();
    final String? bearer;
    try {
      bearer = _bearerStore.read();
    } catch (_) {
      clearLocalSession();
      throw const ChatFailure(ChatFailureKind.unauthorized);
    }
    if (bearer == null || !_validBearer(bearer)) {
      clearLocalSession();
      throw const ChatFailure(ChatFailureKind.unauthorized);
    }
    return bearer;
  }

  static bool _validBearer(String value) =>
      value.length <= 113 && _bearerPattern.hasMatch(value);

  @override
  Future<MobileSession> exchange(String enrollmentBearer) async {
    _requireIdle();
    if (activeSession != null) {
      throw const ChatFailure(ChatFailureKind.conflict);
    }
    if (!_validBearer(enrollmentBearer)) {
      throw const ChatFailure(ChatFailureKind.invalidRequest);
    }
    _busy = true;
    final epoch = _epoch;
    try {
      final result = await _request('POST', [
        'session',
        'exchange',
      ], enrollmentBearer);
      _requireEpoch(epoch);
      _keys(result, {
        'actor_id',
        'device_id',
        'session_id',
        'scope',
        'expires_at',
        'access_token',
        'token_type',
      });
      final session = _sessionFrom(result);
      final bearer = _string(result['access_token']);
      if (result['token_type'] != 'Bearer' ||
          !_validBearer(bearer) ||
          bearer == enrollmentBearer) {
        _protocol();
      }
      try {
        _bearerStore.replace(bearer);
      } catch (_) {
        clearLocalSession();
        throw const ChatFailure(ChatFailureKind.unauthorized);
      }
      _session = session;
      _expiryTimer = Timer(session.expiresAt.difference(_clock()), () {
        if (_epoch == epoch) {
          try {
            clearLocalSession();
          } on ChatFailure {
            // Local authority is gone and invalidation has been emitted.
          }
        }
      });
      return session;
    } finally {
      _busy = false;
    }
  }

  @override
  Future<MobileSession> verifySession() =>
      _read(['session'], (response, current) {
        _keys(response, {
          'actor_id',
          'device_id',
          'session_id',
          'scope',
          'expires_at',
          'chat_count',
        });
        final next = _sessionFrom(response);
        final count = response['chat_count'];
        if (count is! int ||
            count < 0 ||
            count > 50 ||
            next.actorId != current.actorId ||
            next.deviceId != current.deviceId ||
            next.sessionId != current.sessionId ||
            next.expiresAt != current.expiresAt) {
          _protocol();
        }
        if (count != _grants.length && _grants.isNotEmpty) {
          _grants.clear();
          _conversation.clear();
          _invalidations.add(null);
        }
        return _session = MobileSession(
          actorId: next.actorId,
          deviceId: next.deviceId,
          sessionId: next.sessionId,
          expiresAt: next.expiresAt,
          chatCount: count,
        );
      });

  @override
  Future<List<MobileChat>> listChats() => _read(['chats'], (response, _) {
    final rows = _items(response, maximum: 50);
    final ids = <int>{};
    final items = <MobileChat>[];
    for (final row in rows) {
      _keys(row, {'id', 'title', 'kind', 'created_at', 'last_message'});
      final id = _id(row['id']);
      if (!ids.add(id)) _protocol();
      items.add(
        MobileChat(
          id: id,
          title: _string(row['title']),
          kind: switch (row['kind']) {
            'chat' => MobileChatKind.chat,
            'direct' => MobileChatKind.direct,
            'legacy' => MobileChatKind.legacy,
            _ => _protocol(),
          },
          createdAt: _date(row['created_at']),
          lastMessage: row['last_message'] == null
              ? null
              : _id(row['last_message']),
        ),
      );
    }
    if (_grants.any((id) => !ids.contains(id))) _invalidations.add(null);
    _conversation.retainChats(ids);
    _grants
      ..clear()
      ..addAll(ids);
    return List.unmodifiable(items);
  });

  @override
  Future<MobileMessagePage> loadMessages({
    required int chatId,
    int? before,
    int limit = 60,
  }) async {
    if (!_validId(chatId) ||
        (before != null && !_validId(before)) ||
        limit < 1 ||
        limit > 100) {
      throw const ChatFailure(ChatFailureKind.invalidRequest);
    }
    _requireSession();
    if (!_grants.contains(chatId)) {
      throw const ChatFailure(ChatFailureKind.notFound);
    }
    return _read(
      ['chats', '$chatId', 'messages'],
      (response, _) {
        final rows = _items(response, maximum: limit);
        final messages = <MobileMessage>[];
        int previous = 0;
        for (final row in rows) {
          _keys(row, {
            'id',
            'chat_id',
            'role',
            'kind',
            'content',
            'state',
            'created_at',
          });
          final id = _id(row['id']);
          if (_id(row['chat_id']) != chatId ||
              id <= previous ||
              (before != null && id >= before)) {
            _protocol();
          }
          previous = id;
          messages.add(
            MobileMessage(
              id: id,
              chatId: chatId,
              role: switch (row['role']) {
                'user' => MessageRole.user,
                'assistant' => MessageRole.assistant,
                _ => _protocol(),
              },
              kind: switch (row['kind']) {
                'message' => MobileMessageKind.message,
                'initiative' => MobileMessageKind.initiative,
                _ => _protocol(),
              },
              content: _string(row['content']),
              state: switch (row['state']) {
                'queued' => ChatDeliveryState.queued,
                'running' => ChatDeliveryState.running,
                'complete' => ChatDeliveryState.complete,
                'partial' => ChatDeliveryState.partial,
                'failed' => ChatDeliveryState.failed,
                'interrupted' => ChatDeliveryState.interrupted,
                _ => _protocol(),
              },
              createdAt: _date(row['created_at']),
            ),
          );
        }
        return MobileMessagePage(
          chatId: chatId,
          items: messages,
          nextBefore: messages.length == limit ? messages.first.id : null,
        );
      },
      query: {'limit': '$limit', if (before != null) 'before': '$before'},
      chatId: chatId,
    );
  }

  Future<T> _read<T>(
    List<String> path,
    T Function(Map<String, dynamic>, MobileSession) parse, {
    Map<String, String>? query,
    int? chatId,
  }) async {
    _requireIdle();
    final session = _requireSession();
    final bearer = _sessionBearer();
    final epoch = _epoch;
    _busy = true;
    try {
      final result = await _request('GET', path, bearer, query: query);
      _requireEpoch(epoch);
      _requireSession();
      return parse(result, session);
    } on ChatFailure catch (failure) {
      _requireEpoch(epoch);
      if (failure.kind == ChatFailureKind.unauthorized ||
          failure.kind == ChatFailureKind.forbidden ||
          failure.kind == ChatFailureKind.protocol ||
          (failure.kind == ChatFailureKind.notFound && chatId == null)) {
        clearLocalSession();
      } else if (failure.kind == ChatFailureKind.notFound && chatId != null) {
        _grants.remove(chatId);
        _conversation.removeChat(chatId);
        _invalidations.add(null);
      }
      rethrow;
    } finally {
      _busy = false;
    }
  }

  @override
  Future<void> revoke() async {
    if (_disposed || _revoking) {
      throw const ChatFailure(ChatFailureKind.conflict);
    }
    final bearer = _sessionBearer();
    _revoking = true;
    try {
      // Hide content now, even if server revoke times out. Never restore the
      // bearer or auto-retry a POST; caller may need owner-side revocation.
      clearLocalSession();
      final response = await _request('POST', ['session', 'revoke'], bearer);
      _keys(response, {'revoked'});
      if (response['revoked'] != true) _protocol();
    } finally {
      _revoking = false;
    }
  }

  MobileSession _sessionFrom(Map<String, dynamic> data) {
    if (data['actor_id'] != 'owner-local' || data['scope'] != 'chat.read') {
      _protocol();
    }
    final device = _string(data['device_id']);
    final session = _string(data['session_id']);
    final expiration = data['expires_at'];
    if (device.isEmpty ||
        session.isEmpty ||
        expiration is! int ||
        expiration < 1 ||
        expiration > 253402300799) {
      _protocol();
    }
    final expires = DateTime.fromMillisecondsSinceEpoch(
      expiration * 1000,
      isUtc: true,
    );
    final remaining = expires.difference(_clock());
    if (remaining <= Duration.zero) {
      throw const ChatFailure(ChatFailureKind.unauthorized);
    }
    // Server TTL is 900s; tolerate minor clock skew, never accept longer leases.
    if (remaining > const Duration(seconds: 910)) _protocol();
    return MobileSession(
      actorId: 'owner-local',
      deviceId: device,
      sessionId: session,
      expiresAt: expires,
    );
  }

  @override
  Future<MobileConversationCapability> discoverConversation({
    required int chatId,
  }) => _conversation.discover(this, chatId);

  @override
  MobileTextTurnIntent prepareTurn({
    required int chatId,
    required String text,
  }) => _conversation.prepare(this, chatId, text);

  @override
  Future<MobileTextTurnSnapshot> submitTurn(MobileTextTurnIntent intent) =>
      _conversation.submit(this, intent, recover: false);

  @override
  Future<MobileTextTurnSnapshot> recoverUncertainDelivery(
    MobileTextTurnIntent intent,
  ) => _conversation.submit(this, intent, recover: true);

  @override
  Future<MobileTextTurnSnapshot> pollTurn(MobileTextTurnIntent intent) =>
      _conversation.poll(this, intent);

  Future<Map<String, dynamic>> _request(
    String method,
    List<String> path,
    String bearer, {
    Map<String, String>? query,
  }) async => (await _wire(method, path, bearer, query: query)).body;

  Future<_MobileWireResponse> _wire(
    String method,
    List<String> path,
    String bearer, {
    Map<String, String>? query,
    String? body,
    bool conversation = false,
    bool allowPending = false,
  }) async {
    final abort = Completer<void>();
    _aborts.add(abort);
    Future<_MobileWireResponse> perform() async {
      final request = http.AbortableRequest(
        method,
        _origin.replace(
          pathSegments: ['v1', 'mobile', ...path],
          queryParameters: query,
        ),
        abortTrigger: abort.future,
      )..followRedirects = false;
      request.headers.addAll({
        'Authorization': 'Bearer $bearer',
        'Accept': 'application/json',
        'Cache-Control': 'no-store',
        if (body != null) 'Content-Type': 'application/json; charset=utf-8',
      });
      if (body != null) request.bodyBytes = utf8.encode(body);
      final response = await _client.send(request);
      final status = response.statusCode;
      if (status != 200 && !(allowPending && status == 202)) {
        final retry = int.tryParse(response.headers['retry-after'] ?? '');
        if (conversation) {
          final code = status == 401
              ? MobileConversationErrorCode.unauthorized
              : await _conversationErrorCode(response)
                    .catchError(
                      (Object _) => MobileConversationErrorCode.unknown,
                    )
                    .timeout(
                      const Duration(seconds: 1),
                      onTimeout: () => MobileConversationErrorCode.unknown,
                    );
          throw MobileConversationFailure(
            switch (status) {
              400 || 413 || 415 || 422 => ChatFailureKind.invalidRequest,
              401 => ChatFailureKind.unauthorized,
              403 => ChatFailureKind.forbidden,
              404 => ChatFailureKind.notFound,
              409 => ChatFailureKind.conflict,
              429 => ChatFailureKind.rateLimited,
              >= 500 => ChatFailureKind.unavailable,
              _ => ChatFailureKind.protocol,
            },
            code: code,
            statusCode: status,
            retryAfter:
                status == 429 && retry != null && retry >= 0 && retry <= 86400
                ? Duration(seconds: retry)
                : null,
            canRetrySameRequest:
                method == 'GET' && (status == 429 || status >= 500),
          );
        }
        throw ChatFailure(
          switch (status) {
            400 || 413 || 422 => ChatFailureKind.invalidRequest,
            401 => ChatFailureKind.unauthorized,
            403 => ChatFailureKind.forbidden,
            404 => ChatFailureKind.notFound,
            429 => ChatFailureKind.rateLimited,
            >= 500 => ChatFailureKind.unavailable,
            _ => ChatFailureKind.protocol,
          },
          statusCode: status,
          retryAfter:
              status == 429 && retry != null && retry >= 0 && retry <= 86400
              ? Duration(seconds: retry)
              : null,
          canRetrySameRequest:
              method == 'GET' && (status == 429 || status >= 500),
        );
      }
      final contentType = (response.headers['content-type'] ?? '')
          .toLowerCase();
      if (conversation
          ? contentType.split(';').first.trim() != 'application/json'
          : !contentType.startsWith('application/json')) {
        _protocol();
      }
      final bytes = <int>[];
      await for (final chunk in response.stream) {
        if (bytes.length + chunk.length >
            (conversation ? 64 * 1024 : _maxBytes)) {
          _protocol();
        }
        bytes.addAll(chunk);
      }
      return _MobileWireResponse(
        status,
        _object(jsonDecode(utf8.decode(bytes))),
      );
    }

    try {
      return await perform().timeout(
        conversation ? conversationTimeout : requestTimeout,
      );
    } on TimeoutException {
      throw ChatFailure(
        ChatFailureKind.timeout,
        canRetrySameRequest: method == 'GET',
      );
    } on ChatFailure {
      rethrow;
    } on FormatException {
      _protocol();
    } on http.ClientException {
      throw ChatFailure(
        ChatFailureKind.network,
        canRetrySameRequest: method == 'GET',
      );
    } catch (_) {
      // A transport implementation may expose sensitive exception fields.
      throw ChatFailure(
        ChatFailureKind.network,
        canRetrySameRequest: method == 'GET',
      );
    } finally {
      if (!abort.isCompleted) abort.complete();
      _aborts.remove(abort);
    }
  }

  static List<Map<String, dynamic>> _items(
    Map<String, dynamic> map, {
    required int maximum,
  }) {
    _keys(map, {'items'});
    final rows = map['items'];
    if (rows is! List || rows.length > maximum) _protocol();
    return rows.map(_object).toList();
  }

  static Map<String, dynamic> _object(Object? value) {
    if (value is! Map<String, dynamic>) _protocol();
    return value;
  }

  static void _keys(Map<String, dynamic> value, Set<String> keys) {
    if (value.length != keys.length || !value.keys.every(keys.contains)) {
      _protocol();
    }
  }

  static bool _validId(int value) => value > 0 && value <= _maxId;
  static int _id(Object? value) {
    if (value is! int || !_validId(value)) _protocol();
    return value;
  }

  static String _string(Object? value) {
    if (value is! String) _protocol();
    return value;
  }

  static String _date(Object? value) {
    final date = _string(value);
    if (!_datePattern.hasMatch(date) || DateTime.tryParse(date) == null) {
      _protocol();
    }
    return date;
  }

  static Never _protocol() => throw const ChatFailure(ChatFailureKind.protocol);
}
