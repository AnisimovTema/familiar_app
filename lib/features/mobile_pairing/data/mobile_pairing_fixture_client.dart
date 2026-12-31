import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../../chat/domain/chat_repository.dart';
import '../../chat/domain/chat_client_id.dart';
import '../../mobile_scoped/domain/mobile_scoped_conversation_repository.dart';
import '../../mobile_scoped/domain/mobile_scoped_repository.dart';
import '../domain/mobile_pairing.dart';
import '../../organizer/data/mobile_organizer_fixture_repository.dart';
import '../../quick_notes/data/mobile_notes_fixture_repository.dart';
import '../../schedule/data/mobile_schedule_fixture_repository.dart';
import '../../project_organizer/data/mobile_project_organizer_fixture_repository.dart';
import 'pairing_proof.dart';
import 'paired_chat_fixture_codec.dart';

part 'paired_chat_fixture_transport.dart';

/// Separate v0.4 TLS-only lab client. No non-loopback origin, injected insecure
/// HTTP transport, redirect, legacy namespace, production credentials or UI.
/// The caller supplies an independently approved public fixture CA digest.
class MobilePairingFixtureClient implements PairedChatFixtureRepository {
  factory MobilePairingFixtureClient.trustedLoopback({
    required Uri origin,
    required List<int> trustedCaPem,
    required String approvedCaSha256,
    required MobileSessionBearerStore bearerStore,
    DateTime Function()? clock,
    Duration requestTimeout = const Duration(seconds: 10),
    bool enableMockTextFixture = false,
  }) {
    if (origin.scheme != 'https' ||
        !const ['127.0.0.1', '::1'].contains(origin.host) ||
        !origin.hasAuthority ||
        !origin.hasPort ||
        origin.port < 1 ||
        origin.port > 65535 ||
        origin.userInfo.isNotEmpty ||
        origin.hasQuery ||
        origin.hasFragment ||
        (origin.path.isNotEmpty && origin.path != '/') ||
        trustedCaPem.isEmpty ||
        trustedCaPem.length > 65536 ||
        sha256.convert(trustedCaPem).toString() != approvedCaSha256 ||
        requestTimeout <= Duration.zero ||
        requestTimeout > const Duration(seconds: 40)) {
      throw const PairingFailure(PairingFailureKind.originMismatch);
    }
    final SecurityContext security;
    try {
      security = SecurityContext(withTrustedRoots: false)
        ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2
        ..setTrustedCertificatesBytes(List<int>.from(trustedCaPem));
    } catch (_) {
      throw const PairingFailure(PairingFailureKind.originMismatch);
    }
    try {
      bearerStore.clear();
    } catch (_) {
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
    }
    final client = HttpClient(context: security)
      ..connectionTimeout = requestTimeout
      ..autoUncompress = false
      ..findProxy = (_) => 'DIRECT';
    // No badCertificateCallback. Dart validates chain and reference identity.
    return MobilePairingFixtureClient._(
      Uri(scheme: 'https', host: origin.host, port: origin.port),
      approvedCaSha256,
      IOClient(client),
      bearerStore,
      clock ?? DateTime.now,
      requestTimeout,
      enableMockTextFixture,
    );
  }
  MobilePairingFixtureClient._(
    this._origin,
    this._caSha256,
    this._client,
    this._bearerStore,
    this._clock,
    this._timeout,
    this.textFixtureEnabled,
  );

  final Uri _origin;
  final String _caSha256;
  final IOClient _client;
  final MobileSessionBearerStore _bearerStore;
  final DateTime Function() _clock;
  final Duration _timeout;
  @override
  final bool textFixtureEnabled;
  final _invalidations = StreamController<void>.broadcast();
  final _aborts = <Completer<void>>{};
  final _remainingRead = <int>{},
      _remainingConverse = <int>{},
      _discovered = <int>{};
  final _textFixture = _PairedTextFixtureLedger();
  PairedMobileSession? _session;
  Timer? _expiry;
  String? _knownDeviceId, _lastSessionId;
  int _lastAttemptedGeneration = 0, _epoch = 0;
  bool _exchangeBusy = false, _revoking = false, _disposed = false;
  Object? _readTicket;
  static final _sessionPattern = RegExp(r'^mss_[A-Za-z0-9_-]{16}$');
  static final _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$');

  @override
  PairedMobileSession? get activeSession {
    if (_session != null && !_clock().isBefore(_session!.expiresAt)) {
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
    _remainingRead.clear();
    _remainingConverse.clear();
    _textFixture.clear();
    _discovered.clear();
    _readTicket = null;
    _expiry?.cancel();
    _expiry = null;
    for (final abort in _aborts.toList()) {
      if (!abort.isCompleted) abort.complete();
    }
    try {
      _bearerStore.clear();
    } catch (_) {
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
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
      _client.close();
      await _invalidations.close();
    }
  }

  void _requireOpen() {
    if (_disposed) throw const PairingFailure(PairingFailureKind.disposed);
  }

  void _requireEpoch(int epoch) {
    if (epoch != _epoch || _disposed) {
      throw const PairingFailure(PairingFailureKind.unauthorized);
    }
  }

  PairedMobileSession _requireSession() {
    _requireOpen();
    final session = activeSession;
    if (session == null) {
      throw const PairingFailure(PairingFailureKind.unauthorized);
    }
    return session;
  }

  String _bearer() {
    _requireSession();
    final String? bearer;
    try {
      bearer = _bearerStore.read();
    } catch (_) {
      clearLocalSession();
      throw const PairingFailure(PairingFailureKind.keyUnavailable);
    }
    if (bearer == null || !validPairingToken(bearer, 'asm2s_')) {
      clearLocalSession();
      throw const PairingFailure(PairingFailureKind.unauthorized);
    }
    return bearer;
  }

  @override
  Future<PairedMobileSession> exchange(
    PairingEnrollment enrollment, {
    DeviceKeySigner signer = const UnavailableDeviceKeySigner(),
  }) async {
    _requireOpen();
    if (_exchangeBusy || _revoking) {
      throw const PairingFailure(PairingFailureKind.busy);
    }
    validatePairingEnvelope(enrollment, _origin, _caSha256, _clock());
    if ((_knownDeviceId != null && enrollment.deviceId != _knownDeviceId) ||
        enrollment.generation <= _lastAttemptedGeneration) {
      throw const PairingFailure(PairingFailureKind.staleGeneration);
    }
    _exchangeBusy = true;
    try {
      // Owner-issued higher generation supersedes old local authority before
      // any new signing/network wait. Old replies cannot publish afterwards.
      if (_session != null || _readTicket != null) clearLocalSession();
      final epoch = _epoch;
      final String proof;
      try {
        proof = await makePairingProof(enrollment, signer).timeout(_timeout);
      } on TimeoutException {
        throw const PairingFailure(PairingFailureKind.timeout);
      }
      _requireEpoch(epoch);
      validatePairingEnvelope(enrollment, _origin, _caSha256, _clock());
      _knownDeviceId = enrollment.deviceId;
      // Record attempt BEFORE wire request. No same-challenge replay even on
      // connection/timeout/401; a fresh owner-issued generation is required.
      _lastAttemptedGeneration = enrollment.generation;
      final data = await _wire(
        'POST',
        ['session', 'exchange'],
        enrollment.bearer,
        proof: proof,
      );
      _requireEpoch(epoch);
      _keys(data, {
        'actor_id',
        'device_id',
        'session_id',
        'scope',
        'expires_at',
        'access_token',
        'token_type',
      });
      final session = _sessionFrom(data, enrollment.generation);
      final bearer = data['access_token'];
      if (session.deviceId != enrollment.deviceId ||
          session.sessionId == _lastSessionId ||
          data['token_type'] != 'Bearer' ||
          bearer is! String ||
          !validPairingToken(bearer, 'asm2s_')) {
        _protocol();
      }
      try {
        _bearerStore.replace(bearer);
      } catch (_) {
        clearLocalSession();
        throw const PairingFailure(PairingFailureKind.keyUnavailable);
      }
      _session = session;
      _lastSessionId = session.sessionId;
      _remainingRead.addAll(enrollment.readChatIds);
      _remainingConverse.addAll(enrollment.converseChatIds);
      _expiry = Timer(session.expiresAt.difference(_clock()), () {
        if (epoch == _epoch) {
          try {
            clearLocalSession();
          } on PairingFailure {
            /* Local authority already cleared. */
          }
        }
      });
      return session;
    } finally {
      _exchangeBusy = false;
    }
  }

  @override
  Future<PairedMobileSession> verifySession() =>
      _read(['session'], (data, current) {
        _keys(data, {
          'actor_id',
          'device_id',
          'session_id',
          'scope',
          'expires_at',
          'chat_count',
        });
        final next = _sessionFrom(data, current.generation);
        final count = data['chat_count'];
        if (next.deviceId != current.deviceId ||
            next.sessionId != current.sessionId ||
            next.expiresAt != current.expiresAt ||
            count is! int ||
            count < 0 ||
            count > _remainingRead.length) {
          _protocol();
        }
        if (count != _discovered.length && _discovered.isNotEmpty) {
          _discovered.clear();
          _invalidations.add(null);
        }
        return _session = PairedMobileSession(
          deviceId: current.deviceId,
          sessionId: current.sessionId,
          generation: current.generation,
          expiresAt: current.expiresAt,
          chatCount: count,
        );
      });

  @override
  Future<List<MobileChat>> listChats() => _read(['chats'], (data, _) {
    final rows = _items(data, 50);
    final ids = <int>{};
    final result = <MobileChat>[];
    for (final row in rows) {
      _keys(row, {'id', 'title', 'kind', 'created_at', 'last_message'});
      final id = _id(row['id']);
      if (!ids.add(id) || !_remainingRead.contains(id)) _protocol();
      result.add(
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
    if (_remainingRead.any((id) => !ids.contains(id))) _invalidations.add(null);
    // v0.4 can narrow a grant but cannot silently expand it. Once omitted,
    // a chat cannot reappear in this local session without fresh owner pairing.
    _remainingRead.retainAll(ids);
    _remainingConverse.retainAll(ids);
    _textFixture.retainChats(ids);
    _discovered
      ..clear()
      ..addAll(ids);
    return List.unmodifiable(result);
  });

  void _requireChat(int chatId) {
    _requireSession();
    if (!validPairingChatId(chatId)) {
      throw const PairingFailure(PairingFailureKind.invalidRequest);
    }
    if (!_remainingRead.contains(chatId) || !_discovered.contains(chatId)) {
      throw const PairingFailure(PairingFailureKind.notFound);
    }
  }

  @override
  Future<MobileMessagePage> loadMessages({
    required int chatId,
    int? before,
    int limit = 60,
  }) async {
    _requireChat(chatId);
    if (limit < 1 ||
        limit > 100 ||
        (before != null && !validPairingChatId(before))) {
      throw const PairingFailure(PairingFailureKind.invalidRequest);
    }
    return _read(
      ['chats', '$chatId', 'messages'],
      (data, _) {
        final rows = _items(data, limit);
        final result = <MobileMessage>[];
        var previous = 0;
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
          result.add(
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
          items: result,
          nextBefore: result.length == limit ? result.first.id : null,
        );
      },
      chatId: chatId,
      query: {'limit': '$limit', if (before != null) 'before': '$before'},
    );
  }

  @override
  Future<PairedConversationCapability> discoverConversation({
    required int chatId,
  }) async {
    _requireChat(chatId);
    return _read(['chats', '$chatId', 'conversation'], (data, _) {
      _keys(data, {
        'chat_id',
        'scopes',
        'mock',
        'actions_allowed',
        'max_text_chars',
      });
      final scopes = data['scopes'];
      if (_id(data['chat_id']) != chatId ||
          data['mock'] is! bool ||
          data['actions_allowed'] != false ||
          data['max_text_chars'] is! int ||
          data['max_text_chars'] != 3000 ||
          scopes is! List ||
          scopes.isEmpty ||
          scopes.length > 2 ||
          scopes.toSet().length != scopes.length ||
          !scopes.contains('chat.read') ||
          scopes.any(
            (scope) => scope != 'chat.read' && scope != 'chat.converse',
          )) {
        _protocol();
      }
      final converse = scopes.contains('chat.converse');
      if (converse && !_remainingConverse.contains(chatId)) _protocol();
      if (!converse && _remainingConverse.remove(chatId)) {
        _invalidations.add(null);
      }
      _textFixture.setCapability(
        chatId,
        textFixtureEnabled && converse && data['mock'] == true,
      );
      return PairedConversationCapability(
        chatId: chatId,
        canConverse: converse,
        mock: data['mock'] as bool,
      );
    }, chatId: chatId);
  }

  Future<T> _read<T>(
    List<String> path,
    T Function(Map<String, dynamic>, PairedMobileSession) parse, {
    int? chatId,
    Map<String, String>? query,
  }) async {
    _requireOpen();
    if (_exchangeBusy || _revoking || _readTicket != null) {
      throw const PairingFailure(PairingFailureKind.busy);
    }
    final session = _requireSession(), bearer = _bearer(), epoch = _epoch;
    final ticket = Object();
    _readTicket = ticket;
    try {
      final data = await _wire('GET', path, bearer, query: query);
      _requireEpoch(epoch);
      _requireSession();
      return parse(data, session);
    } on PairingFailure catch (failure) {
      _requireEpoch(epoch);
      _requireSession();
      if (failure.kind == PairingFailureKind.unauthorized ||
          failure.kind == PairingFailureKind.forbidden ||
          failure.kind == PairingFailureKind.protocol ||
          (failure.kind == PairingFailureKind.notFound && chatId == null)) {
        clearLocalSession();
      } else if (failure.kind == PairingFailureKind.notFound &&
          chatId != null) {
        _discovered.remove(chatId);
        _remainingRead.remove(chatId);
        _remainingConverse.remove(chatId);
        _textFixture.removeChat(chatId);
        _invalidations.add(null);
      }
      rethrow;
    } finally {
      if (identical(_readTicket, ticket)) _readTicket = null;
    }
  }

  @override
  Future<void> revoke() async {
    _requireOpen();
    if (_exchangeBusy || _revoking) {
      throw const PairingFailure(PairingFailureKind.busy);
    }
    final bearer = _bearer();
    _revoking = true;
    try {
      clearLocalSession();
      final data = await _wire('POST', ['session', 'revoke'], bearer);
      _keys(data, {'revoked'});
      if (data['revoked'] != true) _protocol();
    } finally {
      _revoking = false;
    }
  }

  PairedMobileSession _sessionFrom(Map<String, dynamic> data, int generation) {
    if (data['actor_id'] != 'owner-local' ||
        data['scope'] != 'chat.read' ||
        data['device_id'] is! String ||
        !RegExp(r'^mdv_[A-Za-z0-9_-]{16}$')
            .hasMatch(data['device_id'] as String) ||
        data['session_id'] is! String ||
        !_sessionPattern.hasMatch(data['session_id'] as String)) {
      _protocol();
    }
    final expiration = data['expires_at'];
    if (expiration is! int || expiration <= 0 || expiration > 253402300799) {
      _protocol();
    }
    final expires = DateTime.fromMillisecondsSinceEpoch(
      expiration * 1000,
      isUtc: true,
    );
    final remaining = expires.difference(_clock());
    if (remaining <= Duration.zero) {
      throw const PairingFailure(PairingFailureKind.unauthorized);
    }
    if (remaining > const Duration(seconds: 910)) _protocol();
    return PairedMobileSession(
      deviceId: data['device_id'] as String,
      sessionId: data['session_id'] as String,
      generation: generation,
      expiresAt: expires,
    );
  }

  /// Explicit synthetic notes grants from the trusted fixture bootstrap.
  /// Reuses only this client's pinned HTTPS authority and paired session;
  /// no raw token or arbitrary route leaves the pairing client.
  MobileNotesFixtureRepository openNotesFixture(
    List<NotesFixtureGrant> grants,
  ) {
    final bound = _requireSession();
    bool current() {
      final active = activeSession;
      return !_disposed &&
          active != null &&
          active.sessionId == bound.sessionId &&
          active.deviceId == bound.deviceId &&
          active.generation == bound.generation;
    }

    return MobileNotesFixtureRepository(
      grants: grants,
      sessionCurrent: current,
      sessionInvalidations: invalidations,
      wire: (call) async {
        if (!current() || _exchangeBusy || _revoking) {
          throw const PairingFailure(PairingFailureKind.unauthorized);
        }
        final epoch = _epoch, bearer = _bearer();
        try {
          final result = await _wire(
            call.method,
            call.path,
            bearer,
            query: call.params,
            jsonBody: call.body,
          );
          _requireEpoch(epoch);
          if (!current()) {
            throw const PairingFailure(PairingFailureKind.unauthorized);
          }
          return result;
        } on PairingFailure catch (failure) {
          if (failure.kind == PairingFailureKind.unauthorized &&
              epoch == _epoch) {
            clearLocalSession();
          }
          rethrow;
        }
      },
    );
  }

  /// Explicit synthetic personal organizer.read fixture grant. No project,
  /// action, write, token exposure or change to the pairing exchange.
  MobileOrganizerFixtureRepository openOrganizerReadFixture(
    OrganizerFixtureGrant grant,
  ) {
    final bound = _requireSession();
    bool current() {
      final active = activeSession;
      return !_disposed &&
          active != null &&
          active.sessionId == bound.sessionId &&
          active.deviceId == bound.deviceId &&
          active.generation == bound.generation;
    }

    return MobileOrganizerFixtureRepository(
      grant: grant,
      sessionCurrent: current,
      sessionInvalidations: invalidations,
      wire: (call) async {
        if (!current() || _exchangeBusy || _revoking) {
          throw const PairingFailure(PairingFailureKind.unauthorized);
        }
        final epoch = _epoch, bearer = _bearer();
        try {
          final data = await _wire(
            'GET',
            call.path,
            bearer,
            query: call.params,
          );
          _requireEpoch(epoch);
          if (!current()) {
            throw const PairingFailure(PairingFailureKind.unauthorized);
          }
          return data;
        } on PairingFailure catch (failure) {
          if (failure.kind == PairingFailureKind.unauthorized &&
              epoch == _epoch) {
            clearLocalSession();
          }
          rethrow;
        }
      },
    );
  }

  /// Explicit synthetic personal schedule.read grant. Closed GET vocabulary,
  /// never expose the bearer or ask for calendar provider permission.
  MobileScheduleFixtureRepository openScheduleReadFixture(
    ScheduleFixtureGrant grant,
  ) {
    final bound = _requireSession();
    bool current() {
      final active = activeSession;
      return !_disposed &&
          active != null &&
          active.sessionId == bound.sessionId &&
          active.deviceId == bound.deviceId &&
          active.generation == bound.generation;
    }

    return MobileScheduleFixtureRepository(
      grant: grant,
      sessionCurrent: current,
      sessionInvalidations: invalidations,
      wire: (call) async {
        if (!current() || _exchangeBusy || _revoking) {
          throw const PairingFailure(PairingFailureKind.unauthorized);
        }
        final epoch = _epoch, bearer = _bearer();
        try {
          final data = await _wire(
            'GET',
            call.path,
            bearer,
            query: call.params,
          );
          _requireEpoch(epoch);
          if (!current()) {
            throw const PairingFailure(PairingFailureKind.unauthorized);
          }
          return data;
        } on PairingFailure catch (failure) {
          if (failure.kind == PairingFailureKind.unauthorized &&
              epoch == _epoch) {
            clearLocalSession();
          }
          rethrow;
        }
      },
    );
  }

  /// Fixed synthetic target; metadata is not a grant. Core decides every
  /// project read, independent of chat. The paired session remains opaque.
  MobileProjectOrganizerFixtureRepository openProjectOrganizerReadFixture(
    ProjectOrganizerFixtureTarget target,
  ) {
    final bound = _requireSession();
    bool current() {
      final active = activeSession;
      return !_disposed &&
          active != null &&
          active.sessionId == bound.sessionId &&
          active.deviceId == bound.deviceId &&
          active.generation == bound.generation &&
          active.actorId == bound.actorId;
    }

    return MobileProjectOrganizerFixtureRepository(
      target: target,
      sessionCurrent: current,
      sessionInvalidations: invalidations,
      wire: (call) async {
        if (!current() || _exchangeBusy || _revoking) {
          throw const PairingFailure(PairingFailureKind.unauthorized);
        }
        final epoch = _epoch, bearer = _bearer();
        try {
          final data = await _wire(
            'GET',
            call.path,
            bearer,
            query: call.params,
          );
          _requireEpoch(epoch);
          if (!current()) {
            throw const PairingFailure(PairingFailureKind.unauthorized);
          }
          return data;
        } on PairingFailure catch (failure) {
          if (failure.kind == PairingFailureKind.unauthorized &&
              epoch == _epoch) {
            clearLocalSession();
          }
          rethrow;
        }
      },
    );
  }

  @override
  MobileTextTurnIntent prepareTextTurn({
    required int chatId,
    required String text,
  }) => _textFixture.prepare(this, chatId, text);
  @override
  Future<MobileTextTurnSnapshot> submitTextTurn(MobileTextTurnIntent intent) =>
      _textFixture.contact(this, intent, submit: true);
  @override
  Future<MobileTextTurnSnapshot> pollTextTurn(MobileTextTurnIntent intent) =>
      _textFixture.contact(this, intent, submit: false);

  Future<Map<String, dynamic>> _wire(
    String method,
    List<String> path,
    String bearer, {
    String? proof,
    Map<String, String>? query,
    Map<String, Object?>? jsonBody,
    bool conversationSnapshot = false,
  }) async {
    final abort = Completer<void>();
    _aborts.add(abort);
    Future<Map<String, dynamic>> perform() async {
      final request =
          http.AbortableRequest(
              method,
              _origin.replace(
                pathSegments: ['v1', 'mobile', ...path],
                queryParameters: query,
              ),
              abortTrigger: abort.future,
            )
            ..followRedirects = false
            ..headers.addAll({
              'Authorization': 'Bearer $bearer',
              'Accept': 'application/json',
              'Cache-Control': 'no-store',
              'X-Assistessa-Pairing-Proof': ?proof,
            });
      // Pairing/read endpoints remain bodyless; only closed notes and
      // synthetic text turn operations supply JSON.
      if (jsonBody != null) {
        request.headers['Content-Type'] = 'application/json; charset=utf-8';
        request.bodyBytes = utf8.encode(jsonEncode(jsonBody));
      }
      final response = await _client.send(request);
      final status = response.statusCode;
      if (status != 200 && !(conversationSnapshot && status == 202)) {
        final retry = int.tryParse(response.headers['retry-after'] ?? '');
        throw PairingFailure(
          switch (status) {
            400 || 413 || 415 || 422 => PairingFailureKind.invalidRequest,
            401 => PairingFailureKind.unauthorized,
            403 => PairingFailureKind.forbidden,
            404 => PairingFailureKind.notFound,
            409 => PairingFailureKind.conflict,
            429 => PairingFailureKind.rateLimited,
            >= 500 => PairingFailureKind.unavailable,
            _ => PairingFailureKind.protocol,
          },
          statusCode: status,
          retryAfter:
              status == 429 && retry != null && retry >= 0 && retry <= 86400
              ? Duration(seconds: retry)
              : null,
        );
      }
      if ((response.headers['content-type'] ?? '')
              .toLowerCase()
              .split(';')
              .first
              .trim() !=
          'application/json') {
        _protocol();
      }
      final bytes = <int>[];
      await for (final chunk in response.stream) {
        if (bytes.length + chunk.length > 8 * 1024 * 1024) _protocol();
        bytes.addAll(chunk);
      }
      final data = _object(jsonDecode(utf8.decode(bytes)));
      if (conversationSnapshot &&
          ((status == 202) != (data['state'] == 'pending'))) {
        _protocol();
      }
      return data;
    }

    try {
      return await perform().timeout(_timeout);
    } on TimeoutException {
      throw const PairingFailure(PairingFailureKind.timeout);
    } on PairingFailure {
      rethrow;
    } on FormatException {
      _protocol();
    } catch (_) {
      throw const PairingFailure(PairingFailureKind.network);
    } finally {
      if (!abort.isCompleted) abort.complete();
      _aborts.remove(abort);
    }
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

  static List<Map<String, dynamic>> _items(
    Map<String, dynamic> data,
    int maximum,
  ) {
    _keys(data, {'items'});
    final items = data['items'];
    if (items is! List || items.length > maximum) _protocol();
    return items.map(_object).toList();
  }

  static int _id(Object? value) {
    if (value is! int || !validPairingChatId(value)) _protocol();
    return value;
  }

  static String _string(Object? value) {
    if (value is! String) _protocol();
    return value;
  }

  static String _date(Object? value) {
    final text = _string(value);
    if (!_datePattern.hasMatch(text) || DateTime.tryParse(text) == null) {
      _protocol();
    }
    return text;
  }

  static Never _protocol() =>
      throw const PairingFailure(PairingFailureKind.protocol);
}
