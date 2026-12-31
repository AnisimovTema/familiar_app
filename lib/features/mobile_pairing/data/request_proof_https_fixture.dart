import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../chat/domain/chat_repository.dart';
import '../../mobile_scoped/domain/mobile_scoped_repository.dart';
import '../domain/mobile_pairing.dart';
import 'pairing_proof.dart';
import 'delegated_read_lab_port.dart';
import 'request_proof_codec.dart';

Never _protocol() => throw const PairingFailure(PairingFailureKind.protocol);

/// Separate, default-off proof-required HTTPS lab. Never mounted in normal UI,
/// never falls back to the bearer-only v0.4 client or uses real credentials.
final class RequestProofHttpsFixture implements DelegatedReadTransport {
  factory RequestProofHttpsFixture.trustedLoopback({
    bool enabled = false,
    required Uri origin,
    required List<int> trustedCaPem,
    required String approvedCaSha256,
    required RequestProofBinding binding,
    required String volatileBearer,
    required RequestProofLabSigner signer,
    required Future<bool> Function(RequestProofIntent) approve,
    DateTime Function()? clock,
    Duration timeout = const Duration(seconds: 10),
  }) {
    if (!enabled) throw const PairingFailure(PairingFailureKind.forbidden);
    if (origin.scheme != 'https' ||
        origin.host != '127.0.0.1' ||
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
        timeout <= Duration.zero ||
        timeout > const Duration(seconds: 20)) {
      throw const PairingFailure(PairingFailureKind.originMismatch);
    }
    final sessionClock = clock ?? DateTime.now;
    final currentUnix = sessionClock().millisecondsSinceEpoch ~/ 1000;
    final lifetime = binding.sessionExpiresAt - currentUnix;
    final authorizationLifetime = binding.authorizationExpiresAt - currentUnix;
    if (lifetime <= 0 ||
        lifetime > 900 ||
        authorizationLifetime <= 0 ||
        (binding.requestKeyExpiresAt != null && authorizationLifetime > 300)) {
      throw const PairingFailure(PairingFailureKind.expiredEnrollment);
    }
    if (RequestProofBinding.hashVolatileBearer(volatileBearer) !=
        binding.bearerSha256) {
      throw const PairingFailure(PairingFailureKind.forbidden);
    }
    final SecurityContext security;
    try {
      security = SecurityContext(withTrustedRoots: false)
        ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2
        ..setTrustedCertificatesBytes(List<int>.from(trustedCaPem));
    } catch (_) {
      throw const PairingFailure(PairingFailureKind.originMismatch);
    }
    final canonicalOrigin = Uri(
      scheme: 'https',
      host: origin.host,
      port: origin.port,
    );
    final client = HttpClient(context: security)
      ..connectionTimeout = timeout
      ..autoUncompress = false
      ..maxConnectionsPerHost = 1
      ..findProxy = (_) => 'DIRECT';
    // Dart direct HttpClient uses this secure socket without another TLS upgrade.
    // The returned socket future is fulfilled only AFTER normal CA/hostname
    // validation and exact peer DER fingerprint, before any HTTP header write.
    // No badCertificateCallback, proxy or redirect; explicit fixture CA only.
    client.connectionFactory = (uri, proxyHost, proxyPort) async {
      if (proxyHost != null ||
          proxyPort != null ||
          uri.scheme != canonicalOrigin.scheme ||
          uri.host != canonicalOrigin.host ||
          uri.port != canonicalOrigin.port ||
          uri.hasQuery ||
          uri.hasFragment ||
          uri.userInfo.isNotEmpty) {
        throw const PairingFailure(PairingFailureKind.originMismatch);
      }
      final pending = await SecureSocket.startConnect(
        canonicalOrigin.host,
        canonicalOrigin.port,
        context: security,
        supportedProtocols: const ['http/1.1'],
      );
      var cancelled = false;
      SecureSocket? connected;
      final vetted = pending.socket.then<Socket>((socket) {
        connected = socket;
        final cert = socket.peerCertificate;
        if (cancelled ||
            cert == null ||
            sha256.convert(cert.der).toString() != binding.tlsLeafSha256) {
          socket.destroy();
          throw const PairingFailure(PairingFailureKind.originMismatch);
        }
        return socket;
      });
      return ConnectionTask.fromSocket<Socket>(vetted, () {
        cancelled = true;
        pending.cancel();
        connected?.destroy();
      });
    };
    return RequestProofHttpsFixture._(
      canonicalOrigin,
      client,
      binding,
      volatileBearer,
      signer,
      approve,
      sessionClock,
      timeout,
    );
  }

  RequestProofHttpsFixture._(
    this._origin,
    this._client,
    this._binding,
    this._bearer,
    RequestProofLabSigner signer,
    Future<bool> Function(RequestProofIntent) approve,
    this._clock,
    this._timeout,
  ) {
    _gate = RequestProofLabGate(
      currentBinding: () => _binding,
      nowUnix: _now,
      signer: signer,
      approve: approve,
    );
    _expiry = Timer(
      DateTime.fromMillisecondsSinceEpoch(
        _binding!.authorizationExpiresAt * 1000,
        isUtc: true,
      ).difference(_clock()),
      close,
    );
  }
  final Uri _origin;
  final HttpClient _client;
  RequestProofBinding? _binding;
  String? _bearer;
  final DateTime Function() _clock;
  final Duration _timeout;
  late final RequestProofLabGate _gate;
  Timer? _expiry;
  bool _busy = false, _closed = false;
  final _invalidations = StreamController<void>.broadcast();
  int _now() => _clock().millisecondsSinceEpoch ~/ 1000;
  @override
  bool get isOpen =>
      !_closed && _binding != null && _binding!.authorizationExpiresAt > _now();
  @override
  Stream<void> get invalidations => _invalidations.stream;

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _expiry?.cancel();
    _expiry = null;
    _binding = null;
    _bearer = null;
    _gate.close();
    _client.close(force: true);
    _invalidations.add(null);
    unawaited(_invalidations.close());
  }

  void _requireOpen() {
    if (!isOpen) {
      close();
      throw const PairingFailure(PairingFailureKind.unauthorized);
    }
  }

  Future<Map<String, dynamic>> _wire(
    String method,
    String path,
    Map<String, String> proofHeaders,
  ) async {
    _requireOpen();
    final uri = Uri(
      scheme: 'https',
      host: _origin.host,
      port: _origin.port,
      path: path,
    );
    if (uri.path != path || uri.hasQuery || uri.hasFragment) _protocol();
    final request = await _client.openUrl(method, uri);
    _requireOpen();
    request
      ..followRedirects = false
      ..persistentConnection = false
      ..contentLength = 0;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_bearer');
    request.headers.set('X-Assistessa-Proof-Version', '1');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    for (final entry in proofHeaders.entries) {
      request.headers.set(entry.key, entry.value);
    }
    final response = await request.close();
    _requireOpen();
    final certificate = response.certificate;
    if (certificate == null ||
        sha256.convert(certificate.der).toString() != _binding!.tlsLeafSha256) {
      throw const PairingFailure(PairingFailureKind.originMismatch);
    }
    if (response.statusCode == 401) {
      throw const PairingFailure(PairingFailureKind.unauthorized);
    }
    if (response.statusCode == 413) {
      throw const PairingFailure(PairingFailureKind.unavailable);
    }
    if (response.statusCode != 200 ||
        response.headers.value(HttpHeaders.cacheControlHeader) != 'no-store' ||
        response.headers.value('X-Content-Type-Options') != 'nosniff' ||
        response.headers.contentType?.mimeType != 'application/json' ||
        response.headers.value(HttpHeaders.contentEncodingHeader) != null ||
        response.contentLength > 262144) {
      _protocol();
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      _requireOpen();
      if (bytes.length + chunk.length > 262144) _protocol();
      bytes.add(chunk);
    }
    _requireOpen();
    final raw = utf8.decode(bytes.takeBytes());
    final decoded = jsonDecode(raw);
    // Exact compact fixture JSON; verifies no duplicate keys or ambiguous
    // escapes before passing a decoded map to the canonical proof codec.
    if (decoded is! Map<String, dynamic> || jsonEncode(decoded) != raw) {
      _protocol();
    }
    return decoded;
  }

  Future<T> _perform<T>(
    RequestProofIntent intent,
    T Function(Map<String, dynamic>, RequestProofBinding) decode,
  ) async {
    _requireOpen();
    if (_busy) throw const PairingFailure(PairingFailureKind.busy);
    final binding = _binding!;
    if (intent.chatId != null && !binding.readChatIds.contains(intent.chatId)) {
      throw const PairingFailure(PairingFailureKind.forbidden);
    }
    _busy = true;
    try {
      final challengeData = await _wire(
        'POST',
        '/v1/mobile/proof/v1/challenge',
        {
          'X-Assistessa-Proof-Method': intent.method,
          'X-Assistessa-Proof-Route': intent.route,
        },
      ).timeout(_timeout);
      final challenge = RequestProofChallenge.parse(challengeData);
      final signature = await _gate.sign(challenge, intent).timeout(_timeout);
      _requireOpen();
      final result = await _wire(intent.method, intent.route, {
        'X-Assistessa-Proof-Nonce': challenge.nonce,
        'X-Assistessa-Request-Proof': signature,
      }).timeout(_timeout);
      _requireOpen();
      if (challenge.expiresAt <= _now()) {
        throw const PairingFailure(PairingFailureKind.expiredEnrollment);
      }
      return decode(result, binding);
    } on PairingFailure {
      close();
      rethrow;
    } on TimeoutException {
      close();
      throw const PairingFailure(PairingFailureKind.timeout);
    } on HandshakeException {
      close();
      throw const PairingFailure(PairingFailureKind.originMismatch);
    } on SocketException {
      close();
      throw const PairingFailure(PairingFailureKind.network);
    } catch (_) {
      close();
      throw const PairingFailure(PairingFailureKind.protocol);
    } finally {
      _busy = false;
    }
  }

  @override
  Future<PairedMobileSession> verifySession() => _perform(
    RequestProofIntent('GET', '/v1/mobile/session', const []),
    (data, binding) {
      final expected = {
        'version': 1,
        'actor_id': 'owner-local',
        'device_id': binding.deviceId,
        'session_id': binding.sessionId,
        'generation': binding.generation,
        'scope': 'chat.read',
        'expires_at': binding.sessionExpiresAt,
      };
      if (data.length != expected.length ||
          data['version'] is! int ||
          data['generation'] is! int ||
          data['expires_at'] is! int ||
          expected.entries.any((e) => data[e.key] != e.value)) {
        _protocol();
      }
      return PairedMobileSession(
        deviceId: binding.deviceId,
        sessionId: binding.sessionId,
        generation: binding.generation,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
          binding.authorizationExpiresAt * 1000,
          isUtc: true,
        ),
      );
    },
  );

  @override
  Future<MobileMessagePage> loadMessages(int chatId) => _perform(
    RequestProofIntent('GET', '/v1/mobile/chats/$chatId/messages', const []),
    (data, _) {
      if (data.length != 2 ||
          data['version'] is! int ||
          data['version'] != 1 ||
          data['items'] is! List) {
        _protocol();
      }
      final rows = data['items'] as List;
      if (rows.length > 60) _protocol();
      final result = <MobileMessage>[];
      var last = 0;
      const keys = {
        'id',
        'chat_id',
        'role',
        'kind',
        'content',
        'state',
        'created_at',
      };
      for (final row in rows) {
        if (row is! Map<String, dynamic> ||
            row.length != keys.length ||
            !row.keys.every(keys.contains)) {
          _protocol();
        }
        final id = row['id'],
            content = row['content'],
            created = row['created_at'];
        if (id is! int ||
            !validPairingChatId(id) ||
            id <= last ||
            row['chat_id'] is! int ||
            row['chat_id'] != chatId ||
            content is! String ||
            utf8.encode(content).length > 65536 ||
            created is! String ||
            !RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$')
                .hasMatch(created) ||
            created.length != 19) {
          _protocol();
        }
        last = id;
        result.add(
          MobileMessage(
            id: id,
            chatId: chatId,
            content: content,
            createdAt: created,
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
            state: switch (row['state']) {
              'queued' => ChatDeliveryState.queued,
              'running' => ChatDeliveryState.running,
              'complete' => ChatDeliveryState.complete,
              'partial' => ChatDeliveryState.partial,
              'failed' => ChatDeliveryState.failed,
              'interrupted' => ChatDeliveryState.interrupted,
              _ => _protocol(),
            },
          ),
        );
      }
      // Exact snapshot only; no pagination or inferred delivery/read evidence.
      return MobileMessagePage(chatId: chatId, items: result, nextBefore: null);
    },
  );

  @override
  Future<void> revoke() async {
    try {
      await _perform(
        RequestProofIntent('POST', '/v1/mobile/session/revoke', const []),
        (data, _) {
          if (data.length != 2 ||
              data['version'] is! int ||
              data['version'] != 1 ||
              data['revoked'] != true) {
            _protocol();
          }
        },
      );
    } finally {
      close();
    }
  }
}
