import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/chat_repository.dart';

/// Implemented only by an explicitly authorized owner-session boundary.
/// No concrete secret storage, production URL or guest/read token path is
/// provided here. Return a raw bearer token for the selected chat, or null.
/// Core 0.7.0 itself does not enforce per-chat owner token restrictions;
/// this client scope is defense in depth, not a server ACL.
abstract interface class CoreOwnerTokenProvider {
  Future<String?> readOwnerTokenForChat(int chatId);
}

/// RC7/RC8 API 0.7.0 text-chat transport, not wired to the default demo app.
/// The caller owns [client]'s lifecycle and supplies an approved origin.
/// No action endpoints, global chat listing or inferred approval commands.
/// Normal Core text may be action-capable; do not wire this adapter into a
/// live UI until server authorization and explicit confirmation are reviewed.
class CoreHttpChatRepository implements ChatRepository, ChatHistoryRepository {
  CoreHttpChatRepository({
    required Uri origin,
    required int authorizedChatId,
    required http.Client client,
    required CoreOwnerTokenProvider tokenProvider,
    this.requestTimeout = const Duration(seconds: 10),
    this.turnTimeout = const Duration(minutes: 2),
    this.retryDelay = const Duration(milliseconds: 150),
    bool allowInsecureLoopbackForTests = false,
  }) : _origin = origin,
       _authorizedChatId = authorizedChatId,
       _client = client,
       _tokenProvider = tokenProvider {
    final loopback = origin.host == '127.0.0.1' || origin.host == '::1';
    if (!origin.hasAuthority ||
        origin.host.isEmpty ||
        origin.userInfo.isNotEmpty ||
        origin.hasQuery ||
        origin.hasFragment ||
        (origin.path.isNotEmpty && origin.path != '/') ||
        (origin.scheme != 'https' &&
            !(allowInsecureLoopbackForTests &&
                origin.scheme == 'http' &&
                loopback)) ||
        authorizedChatId <= 0 ||
        authorizedChatId > _maxExactId ||
        requestTimeout <= Duration.zero ||
        turnTimeout <= Duration.zero ||
        retryDelay.isNegative) {
      throw const ChatFailure(ChatFailureKind.invalidRequest);
    }
  }

  final Uri _origin;
  final int _authorizedChatId;
  final http.Client _client;
  final CoreOwnerTokenProvider _tokenProvider;
  final Duration requestTimeout;
  final Duration turnTimeout;
  final Duration retryDelay;

  static final _clientIdPattern = RegExp(r'^[A-Za-z0-9_-]{16,64}$');
  static const _maxResponseBytes = 8 * 1024 * 1024;
  static const _maxExactId = 9007199254740991;

  void _requireChat(String chatId) {
    if (chatId != '$_authorizedChatId') {
      throw const ChatFailure(ChatFailureKind.forbidden);
    }
  }

  Uri _route(List<String> tail, [Map<String, String>? query]) =>
      _origin.replace(
        pathSegments: ['v1', 'chats', '$_authorizedChatId', ...tail],
        queryParameters: query,
      );

  @override
  Stream<TurnSnapshot> send({
    required String chatId,
    required String text,
    required String turnId,
    required ChatTurnMode mode,
  }) async* {
    _requireChat(chatId);
    if (mode != ChatTurnMode.message) {
      throw const ChatFailure(ChatFailureKind.unsupported);
    }
    if (!_clientIdPattern.hasMatch(turnId) ||
        text.trim().isEmpty ||
        text.runes.length > 6000 ||
        utf8.encode(text).length > 12000) {
      throw const ChatFailure(ChatFailureKind.invalidRequest);
    }

    // One immutable payload for every attempt, including an ambiguous timeout
    // after a successful server enqueue. Core rejects conflicts for this key.
    final payload = jsonEncode({
      'client_id': turnId,
      'text': text,
      'mode': 'normal',
    });
    final elapsed = Stopwatch()..start();
    final accepted = await _request(
      'POST',
      _route(['turns']),
      expectedStatus: 202,
      body: payload,
      elapsed: elapsed,
    );
    final serverTurnId = _positiveInt(accepted['id']);
    final userId = _positiveInt(accepted['user_message']);
    final assistantId = _positiveInt(accepted['assistant_message']);
    var previous = _deliveryState(accepted['state']);
    if (userId == assistantId) _badProtocol();
    final user = ChatMessage(
      id: _messageId(userId),
      role: MessageRole.user,
      text: text,
    );

    // POST has no content and no chat_id; the GET must confirm all scoped IDs
    // before exposing server-owned rows. Even terminal POST responses need GET.
    var after = -1;
    var hadRacingState = false;
    while (true) {
      if (elapsed.elapsed >= turnTimeout) {
        throw const ChatFailure(
          ChatFailureKind.timeout,
          canRetrySameRequest: true,
        );
      }
      final current = await _request(
        'GET',
        _route(
          ['turns', '$serverTurnId'],
          {
            'client_id': turnId,
            'after': '$after',
            'wait_ms': '1000',
            'previous': previous.name,
          },
        ),
        expectedStatus: 200,
        elapsed: elapsed,
      );
      if (_positiveInt(current['id']) != serverTurnId ||
          _positiveInt(current['chat_id']) != _authorizedChatId ||
          _positiveInt(current['user_message']) != userId ||
          _positiveInt(current['assistant_message']) != assistantId ||
          current['mode'] != 'normal') {
        _badProtocol();
      }
      final state = _deliveryState(current['state']);
      final message = _object(current['message']);
      if (_positiveInt(message['id']) != assistantId ||
          !_canAdvance(previous, state)) {
        _badProtocol();
      }
      final messageState = _deliveryState(message['state']);
      if (messageState != state) {
        // Core reads the turn and message in separate SELECTs. One forward
        // race can happen while its worker commits; never publish that row.
        if (hadRacingState || !_canAdvance(state, messageState)) _badProtocol();
        hadRacingState = true;
        previous = state;
        after = -1;
        continue;
      }
      hadRacingState = false;
      final content = _string(message['content']);
      final terminal = _isTerminal(state);
      yield TurnSnapshot(
        chatId: chatId,
        turnId: turnId,
        serverTurnId: serverTurnId,
        acceptedUserMessageId: user.id,
        state: state,
        isFinal: terminal,
        messages: [
          user,
          ChatMessage(
            id: _messageId(assistantId),
            role: MessageRole.assistant,
            text: content,
            state: state,
          ),
        ],
      );
      if (terminal) return;
      previous = state;
      // The server compares Python len(), i.e. Unicode code points, not UTF-16.
      final length = content.runes.length;
      after = length <= 131072 ? length : -1;
      // Resist an endpoint returning unchanged snapshots without long polling.
      await _pause(elapsed);
    }
  }

  @override
  Future<ChatHistoryPage> loadMessages({
    required String chatId,
    int? before,
    int limit = 60,
  }) async {
    _requireChat(chatId);
    if (limit < 1 ||
        limit > 100 ||
        (before != null && (before <= 0 || before > _maxExactId))) {
      throw const ChatFailure(ChatFailureKind.invalidRequest);
    }
    final result = await _request(
      'GET',
      _route(
        ['messages'],
        {if (before != null) 'before': '$before', 'limit': '$limit'},
      ),
      expectedStatus: 200,
    );
    final items = result['items'];
    if (items is! List || items.length > limit) _badProtocol();
    final messages = <ChatMessage>[];
    var previous = 0;
    int? oldest;
    for (final item in items) {
      final row = _object(item);
      final id = _positiveInt(row['id']);
      if (_positiveInt(row['chat_id']) != _authorizedChatId ||
          id <= previous ||
          (before != null && id >= before)) {
        _badProtocol();
      }
      final role = switch (row['role']) {
        'user' => MessageRole.user,
        'assistant' => MessageRole.assistant,
        _ => _badProtocol(),
      };
      messages.add(
        ChatMessage(
          id: _messageId(id),
          role: role,
          text: _string(row['content']),
          state: _deliveryState(row['state']),
        ),
      );
      oldest ??= id;
      previous = id;
    }
    return ChatHistoryPage(
      chatId: chatId,
      messages: messages,
      nextBefore: messages.length == limit ? oldest : null,
    );
  }

  @override
  Future<ProposalReceipt> decide({
    required ChatProposal proposal,
    required ProposalDecision decision,
  }) async {
    // No production approval route has been authorized. No HTTP request,
    // command synthesis, biometric imitation or action inference.
    throw const ChatFailure(ChatFailureKind.unsupported);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    Uri uri, {
    required int expectedStatus,
    String? body,
    Stopwatch? elapsed,
  }) async {
    for (var attempt = 0; ; attempt++) {
      try {
        final remaining = elapsed == null
            ? requestTimeout
            : turnTimeout - elapsed.elapsed;
        if (remaining <= Duration.zero) _timedOut();
        final timeout = requestTimeout < remaining ? requestTimeout : remaining;
        return await _once(method, uri, expectedStatus, body, timeout);
      } on ChatFailure catch (failure) {
        final transient = switch (failure.kind) {
          ChatFailureKind.network || ChatFailureKind.timeout => true,
          ChatFailureKind.unavailable => const [
            502,
            503,
            504,
          ].contains(failure.statusCode),
          _ => false,
        };
        // One bounded retry only, preserving request and correlation id.
        // 429/409/401 etc. are returned to the caller, not hammered.
        if (attempt != 0 || !transient || !failure.canRetrySameRequest) {
          rethrow;
        }
        await _pause(elapsed);
      }
    }
  }

  Future<Map<String, dynamic>> _once(
    String method,
    Uri uri,
    int expectedStatus,
    String? body,
    Duration timeout,
  ) async {
    final abort = Completer<void>();
    Future<Map<String, dynamic>> perform() async {
      String? token;
      try {
        token = await _tokenProvider.readOwnerTokenForChat(_authorizedChatId);
      } catch (_) {
        throw const ChatFailure(ChatFailureKind.unauthorized);
      }
      if (token == null ||
          token.isEmpty ||
          !RegExp(r'^[\x21-\x7e]+$').hasMatch(token)) {
        throw const ChatFailure(ChatFailureKind.unauthorized);
      }
      if (abort.isCompleted) throw TimeoutException('request');
      final request = http.AbortableRequest(
        method,
        uri,
        abortTrigger: abort.future,
      )..followRedirects = false;
      request.headers.addAll({
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json; charset=utf-8',
      });
      if (body != null) request.bodyBytes = utf8.encode(body);
      final response = await _client.send(request);
      final bytes = <int>[];
      await for (final chunk in response.stream) {
        if (bytes.length + chunk.length > _maxResponseBytes) _badProtocol();
        bytes.addAll(chunk);
      }
      if (response.statusCode != expectedStatus) {
        throw _httpFailure(response);
      }
      try {
        return _object(jsonDecode(utf8.decode(bytes)));
      } on FormatException {
        _badProtocol();
      }
    }

    try {
      return await perform().timeout(timeout);
    } on TimeoutException {
      throw const ChatFailure(
        ChatFailureKind.timeout,
        canRetrySameRequest: true,
      );
    } on http.ClientException {
      // Do not surface the raw client exception; its URL or headers may be
      // sensitive. The only retry is the identical scoped request.
      throw const ChatFailure(
        ChatFailureKind.network,
        canRetrySameRequest: true,
      );
    } finally {
      if (!abort.isCompleted) abort.complete();
    }
  }

  ChatFailure _httpFailure(http.StreamedResponse response) {
    final status = response.statusCode;
    final seconds = int.tryParse(response.headers['retry-after'] ?? '');
    return ChatFailure(
      switch (status) {
        400 || 413 || 422 => ChatFailureKind.invalidRequest,
        401 => ChatFailureKind.unauthorized,
        403 => ChatFailureKind.forbidden,
        404 => ChatFailureKind.notFound,
        409 => ChatFailureKind.conflict,
        429 => ChatFailureKind.rateLimited,
        >= 500 => ChatFailureKind.unavailable,
        _ => ChatFailureKind.protocol,
      },
      statusCode: status,
      retryAfter: seconds != null && seconds >= 0 && seconds <= 86400
          ? Duration(seconds: seconds)
          : null,
      canRetrySameRequest: status == 429 || status >= 500,
    );
  }

  static String _messageId(int id) => 'core:$id';

  static Map<String, dynamic> _object(Object? value) {
    if (value is! Map<String, dynamic>) _badProtocol();
    return value;
  }

  static int _positiveInt(Object? value) {
    if (value is! int || value <= 0 || value > _maxExactId) _badProtocol();
    return value;
  }

  static String _string(Object? value) {
    if (value is! String) _badProtocol();
    return value;
  }

  static ChatDeliveryState _deliveryState(Object? value) => switch (value) {
    'queued' => ChatDeliveryState.queued,
    'running' => ChatDeliveryState.running,
    'complete' => ChatDeliveryState.complete,
    'partial' => ChatDeliveryState.partial,
    'failed' => ChatDeliveryState.failed,
    'interrupted' => ChatDeliveryState.interrupted,
    _ => _badProtocol(),
  };

  Future<void> _pause(Stopwatch? elapsed) async {
    if (retryDelay <= Duration.zero) return;
    final remaining = elapsed == null
        ? retryDelay
        : turnTimeout - elapsed.elapsed;
    if (remaining <= Duration.zero) _timedOut();
    await Future<void>.delayed(retryDelay < remaining ? retryDelay : remaining);
  }

  static bool _isTerminal(ChatDeliveryState state) =>
      state != ChatDeliveryState.queued && state != ChatDeliveryState.running;

  static bool _canAdvance(ChatDeliveryState from, ChatDeliveryState to) =>
      from == to ||
      from == ChatDeliveryState.queued ||
      (from == ChatDeliveryState.running && _isTerminal(to));

  static Never _timedOut() => throw const ChatFailure(
    ChatFailureKind.timeout,
    canRetrySameRequest: true,
  );

  static Never _badProtocol() =>
      throw const ChatFailure(ChatFailureKind.protocol);
}
