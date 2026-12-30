part of 'mobile_scoped_http_repository.dart';

class _MobileWireResponse {
  const _MobileWireResponse(this.status, this.body);
  final int status;
  final Map<String, dynamic> body;
}

Future<MobileConversationErrorCode> _conversationErrorCode(
  http.StreamedResponse response,
) async {
  if (!(response.headers['content-type'] ?? '').toLowerCase().startsWith(
    'application/json',
  )) {
    return MobileConversationErrorCode.unknown;
  }
  final bytes = <int>[];
  await for (final chunk in response.stream) {
    if (bytes.length + chunk.length > 4096) {
      return MobileConversationErrorCode.unknown;
    }
    bytes.addAll(chunk);
  }
  try {
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map || json.length != 1) {
      return MobileConversationErrorCode.unknown;
    }
    return switch (json['code']) {
      'unauthorized' => MobileConversationErrorCode.unauthorized,
      'converse_not_granted' => MobileConversationErrorCode.converseNotGranted,
      'forbidden' => MobileConversationErrorCode.forbidden,
      'mobile_local_only' => MobileConversationErrorCode.mobileLocalOnly,
      'not_found' => MobileConversationErrorCode.notFound,
      'client_id_conflict' => MobileConversationErrorCode.clientIdConflict,
      'conversation_busy' => MobileConversationErrorCode.conversationBusy,
      'unexpected_body' => MobileConversationErrorCode.unexpectedBody,
      'unsupported_media_type' =>
        MobileConversationErrorCode.unsupportedMediaType,
      'validation' => MobileConversationErrorCode.validation,
      'rate_limit' => MobileConversationErrorCode.rateLimit,
      'turn_quota' => MobileConversationErrorCode.turnQuota,
      'auth_unavailable' => MobileConversationErrorCode.authUnavailable,
      _ => MobileConversationErrorCode.unknown,
    };
  } on FormatException {
    return MobileConversationErrorCode.unknown;
  }
}

enum _IntentPhase { prepared, uncertain, pending, terminal, rejected }

class _IntentRecord {
  _IntentRecord(this.intent, this.deviceId, this.sessionId, this.epoch);
  final MobileTextTurnIntent intent;
  final String deviceId;
  final String sessionId;
  final int epoch;
  _IntentPhase phase = _IntentPhase.prepared;
  bool recoveryUsed = false;
  DateTime? lastContact;
  DateTime? createdAt;
}

/// Only scoped session-owned fixture turns, deliberately not Core history or
/// ChatRepository. Records are volatile, bounded, and cleared with authority.
class _MobileConversationLedger {
  final _capabilities = <int, MobileConversationCapability>{};
  final _records = <String, _IntentRecord>{};

  void clear() {
    _capabilities.clear();
    _records.clear();
  }

  void removeChat(int id) {
    _capabilities.remove(id);
    _records.removeWhere((_, record) => record.intent.chatId == id);
  }

  void retainChats(Set<int> ids) {
    _capabilities.removeWhere((id, _) => !ids.contains(id));
    _records.removeWhere((_, record) => !ids.contains(record.intent.chatId));
  }

  void _requireFeature(MobileScopedHttpRepository repo) {
    if (!repo.enableMockConversationFixture) {
      throw const ChatFailure(ChatFailureKind.unsupported);
    }
  }

  MobileSession _requireChat(MobileScopedHttpRepository repo, int chatId) {
    _requireFeature(repo);
    if (!MobileScopedHttpRepository._validId(chatId)) {
      throw const ChatFailure(ChatFailureKind.invalidRequest);
    }
    final session = repo._requireSession();
    if (!repo._grants.contains(chatId)) {
      throw const ChatFailure(ChatFailureKind.notFound);
    }
    return session;
  }

  MobileConversationCapability _requireCapability(int chatId) {
    final capability = _capabilities[chatId];
    if (capability == null || !capability.canConverse) {
      throw const MobileConversationFailure(
        ChatFailureKind.forbidden,
        code: MobileConversationErrorCode.converseNotGranted,
      );
    }
    return capability;
  }

  Future<MobileConversationCapability> discover(
    MobileScopedHttpRepository repo,
    int chatId,
  ) async {
    _requireChat(repo, chatId);
    return _perform(repo, chatId, ['chats', '$chatId', 'conversation'], (wire) {
      final data = wire.body;
      MobileScopedHttpRepository._keys(data, {
        'chat_id',
        'scopes',
        'mock',
        'actions_allowed',
        'max_text_chars',
      });
      final scopes = data['scopes'];
      if (data['chat_id'] is! int ||
          data['chat_id'] != chatId ||
          data['mock'] != true ||
          data['actions_allowed'] != false ||
          data['max_text_chars'] is! int ||
          data['max_text_chars'] != 3000 ||
          scopes is! List ||
          scopes.isEmpty ||
          scopes.length > 2 ||
          !scopes.contains('chat.read') ||
          scopes.toSet().length != scopes.length ||
          scopes.any(
            (scope) => scope != 'chat.read' && scope != 'chat.converse',
          )) {
        MobileScopedHttpRepository._protocol();
      }
      final capability = MobileConversationCapability(
        chatId: chatId,
        canConverse: scopes.contains('chat.converse'),
        maxTextChars: 3000,
      );
      if (!capability.canConverse) {
        if (_capabilities[chatId]?.canConverse == true ||
            _records.values.any((record) => record.intent.chatId == chatId)) {
          removeChat(chatId);
          repo._invalidations.add(null);
        }
      }
      _capabilities[chatId] = capability;
      return capability;
    });
  }

  MobileTextTurnIntent prepare(
    MobileScopedHttpRepository repo,
    int chatId,
    String text,
  ) {
    final session = _requireChat(repo, chatId);
    repo._requireIdle();
    final capability = _requireCapability(chatId);
    if (!_validText(text, capability.maxTextChars)) {
      throw const ChatFailure(ChatFailureKind.invalidRequest);
    }
    if (_records.length >= 1000) {
      throw const MobileConversationFailure(
        ChatFailureKind.rateLimited,
        code: MobileConversationErrorCode.turnQuota,
      );
    }
    var id = newChatClientId();
    while (_records.containsKey(id)) {
      id = newChatClientId();
    }
    final intent = MobileTextTurnIntent(
      chatId: chatId,
      clientId: id,
      text: text,
    );
    if (utf8.encode(_payload(intent)).length > 16384) {
      throw const ChatFailure(ChatFailureKind.invalidRequest);
    }
    _records[id] = _IntentRecord(
      intent,
      session.deviceId,
      session.sessionId,
      repo._epoch,
    );
    return intent;
  }

  _IntentRecord _requireIntent(
    MobileScopedHttpRepository repo,
    MobileTextTurnIntent intent,
  ) {
    final session = _requireChat(repo, intent.chatId);
    repo._requireIdle();
    _requireCapability(intent.chatId);
    final record = _records[intent.clientId];
    if (record == null ||
        !identical(record.intent, intent) ||
        record.epoch != repo._epoch ||
        record.deviceId != session.deviceId ||
        record.sessionId != session.sessionId) {
      throw const ChatFailure(ChatFailureKind.forbidden);
    }
    return record;
  }

  static String _payload(MobileTextTurnIntent intent) =>
      jsonEncode({'client_id': intent.clientId, 'text': intent.text});

  static bool _validText(String value, int maximum) {
    if (value.trim().isEmpty ||
        value.contains('\u0000') ||
        value.runes.length > maximum) {
      return false;
    }
    final units = value.codeUnits;
    for (var i = 0; i < units.length; i++) {
      final unit = units[i];
      if (unit >= 0xD800 && unit <= 0xDBFF) {
        if (++i >= units.length || units[i] < 0xDC00 || units[i] > 0xDFFF) {
          return false;
        }
      } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
        return false;
      }
    }
    return true;
  }

  void _spaced(MobileScopedHttpRepository repo, _IntentRecord record) {
    final last = record.lastContact;
    if (last != null) {
      final remaining =
          const Duration(seconds: 1) - repo._clock().difference(last);
      if (remaining > Duration.zero) {
        throw ChatFailure(ChatFailureKind.rateLimited, retryAfter: remaining);
      }
    }
    record.lastContact = repo._clock();
  }

  Future<MobileTextTurnSnapshot> submit(
    MobileScopedHttpRepository repo,
    MobileTextTurnIntent intent, {
    required bool recover,
  }) async {
    final record = _requireIntent(repo, intent);
    if (recover) {
      if (record.phase != _IntentPhase.uncertain || record.recoveryUsed) {
        throw const ChatFailure(ChatFailureKind.conflict);
      }
      _spaced(repo, record);
      record.recoveryUsed = true;
    } else {
      if (record.phase != _IntentPhase.prepared) {
        throw const ChatFailure(ChatFailureKind.conflict);
      }
      record.lastContact = repo._clock();
    }
    // A transport failure may occur after the server reserved the immutable
    // request. No implicit retry; only explicit recovery of this same intent.
    record.phase = _IntentPhase.uncertain;
    try {
      return await _perform(
        repo,
        intent.chatId,
        ['chats', '${intent.chatId}', 'conversation', 'turns'],
        (wire) => _snapshot(wire, record),
        body: _payload(intent),
        allowPending: true,
      );
    } on ChatFailure catch (failure) {
      if (identical(_records[intent.clientId], record) &&
          failure.kind != ChatFailureKind.network &&
          failure.kind != ChatFailureKind.timeout &&
          failure.kind != ChatFailureKind.unavailable) {
        record.phase = _IntentPhase.rejected;
      }
      rethrow;
    }
  }

  Future<MobileTextTurnSnapshot> poll(
    MobileScopedHttpRepository repo,
    MobileTextTurnIntent intent,
  ) async {
    final record = _requireIntent(repo, intent);
    if (record.phase != _IntentPhase.pending &&
        record.phase != _IntentPhase.uncertain) {
      throw const ChatFailure(ChatFailureKind.conflict);
    }
    _spaced(repo, record);
    return _perform(
      repo,
      intent.chatId,
      ['chats', '${intent.chatId}', 'conversation', 'turns', intent.clientId],
      (wire) => _snapshot(wire, record),
      allowPending: true,
      preserveUncertainOnNotFound: record.phase == _IntentPhase.uncertain,
    );
  }

  Future<T> _perform<T>(
    MobileScopedHttpRepository repo,
    int chatId,
    List<String> path,
    T Function(_MobileWireResponse) parse, {
    String? body,
    bool allowPending = false,
    bool preserveUncertainOnNotFound = false,
  }) async {
    repo._requireIdle();
    _requireChat(repo, chatId);
    final bearer = repo._sessionBearer();
    final epoch = repo._epoch;
    repo._busy = true;
    try {
      final wire = await repo._wire(
        body == null ? 'GET' : 'POST',
        path,
        bearer,
        body: body,
        conversation: true,
        allowPending: allowPending,
      );
      repo._requireEpoch(epoch);
      repo._requireSession();
      if (!repo._grants.contains(chatId)) {
        throw const ChatFailure(ChatFailureKind.notFound);
      }
      return parse(wire);
    } on ChatFailure catch (failure) {
      repo._requireEpoch(epoch);
      repo._requireSession();
      if (failure.kind == ChatFailureKind.unauthorized ||
          failure.kind == ChatFailureKind.protocol ||
          (failure.kind == ChatFailureKind.forbidden &&
              !(failure is MobileConversationFailure &&
                  failure.code ==
                      MobileConversationErrorCode.converseNotGranted))) {
        repo.clearLocalSession();
      } else if (failure.kind == ChatFailureKind.forbidden) {
        // Converse can be revoked while the read grant is retained.
        removeChat(chatId);
        repo._invalidations.add(null);
      } else if (failure.kind == ChatFailureKind.notFound) {
        // Missing turn and missing grant are intentionally indistinguishable.
        // Require a fresh list + capability discovery before further access.
        repo._grants.remove(chatId);
        _capabilities.remove(chatId);
        if (!preserveUncertainOnNotFound) {
          removeChat(chatId);
        } else {
          _records.removeWhere(
            (_, record) =>
                record.intent.chatId == chatId &&
                record.phase != _IntentPhase.uncertain,
          );
        }
        repo._invalidations.add(null);
      }
      rethrow;
    } finally {
      repo._busy = false;
    }
  }

  MobileTextTurnSnapshot _snapshot(
    _MobileWireResponse wire,
    _IntentRecord record,
  ) {
    final data = wire.body;
    MobileScopedHttpRepository._keys(data, {
      'chat_id',
      'client_id',
      'state',
      'created_at',
      'finished_at',
      'reply',
      'error',
      'mock',
      'actions_allowed',
    });
    if (data['chat_id'] is! int ||
        data['chat_id'] != record.intent.chatId ||
        data['client_id'] != record.intent.clientId ||
        data['mock'] != true ||
        data['actions_allowed'] != false) {
      MobileScopedHttpRepository._protocol();
    }
    final created = _unix(data['created_at']);
    if (record.createdAt != null && record.createdAt != created) {
      MobileScopedHttpRepository._protocol();
    }
    final state = switch (data['state']) {
      'pending' => MobileTextTurnState.pending,
      'completed' => MobileTextTurnState.completed,
      'failed' => MobileTextTurnState.failed,
      _ => MobileScopedHttpRepository._protocol(),
    };
    final finished = data['finished_at'] == null
        ? null
        : _unix(data['finished_at']);
    final reply = data['reply'];
    final error = data['error'];
    MobileTextTurnError? typedError;
    if (state == MobileTextTurnState.pending) {
      if (wire.status != 202 ||
          finished != null ||
          reply != null ||
          error != null) {
        MobileScopedHttpRepository._protocol();
      }
    } else {
      if (wire.status != 200 ||
          finished == null ||
          finished.isBefore(created)) {
        MobileScopedHttpRepository._protocol();
      }
      if (state == MobileTextTurnState.completed) {
        if (reply is! String || !_validText(reply, 4000) || error != null) {
          MobileScopedHttpRepository._protocol();
        }
      } else {
        if (reply != null) MobileScopedHttpRepository._protocol();
        typedError = switch (error) {
          'timeout' => MobileTextTurnError.timeout,
          'transport_failed' => MobileTextTurnError.transportFailed,
          'invalid_reply' => MobileTextTurnError.invalidReply,
          'interrupted' => MobileTextTurnError.interrupted,
          _ => MobileScopedHttpRepository._protocol(),
        };
      }
    }
    record.createdAt = created;
    record.phase = state == MobileTextTurnState.pending
        ? _IntentPhase.pending
        : _IntentPhase.terminal;
    return MobileTextTurnSnapshot(
      chatId: record.intent.chatId,
      clientId: record.intent.clientId,
      state: state,
      createdAt: created,
      finishedAt: finished,
      reply: reply as String?,
      error: typedError,
    );
  }

  static DateTime _unix(Object? value) {
    if (value is! int || value <= 0 || value > 253402300799) {
      MobileScopedHttpRepository._protocol();
    }
    return DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true);
  }
}
