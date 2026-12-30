import '../../chat/domain/chat_repository.dart';

enum MobileChatKind { chat, direct, legacy }

enum MobileMessageKind { message, initiative }

/// Non-secret session descriptor; this is not an account or PIN verification.
class MobileSession {
  const MobileSession({
    required this.actorId,
    required this.deviceId,
    required this.sessionId,
    required this.expiresAt,
    this.chatCount,
  });

  final String actorId;
  final String deviceId;
  final String sessionId;
  final DateTime expiresAt;
  final int? chatCount;
}

class MobileChat {
  const MobileChat({
    required this.id,
    required this.title,
    required this.kind,
    required this.createdAt,
    required this.lastMessage,
  });
  final int id;
  final String title;
  final MobileChatKind kind;

  /// Server calendar string: a timezone is not specified in v0.1.
  final String createdAt;
  final int? lastMessage;
}

class MobileMessage {
  const MobileMessage({
    required this.id,
    required this.chatId,
    required this.role,
    required this.kind,
    required this.content,
    required this.state,
    required this.createdAt,
  });
  final int id;
  final int chatId;
  final MessageRole role;
  final MobileMessageKind kind;
  final String content;
  final ChatDeliveryState state;
  final String createdAt;
}

class MobileMessagePage {
  MobileMessagePage({
    required this.chatId,
    required List<MobileMessage> items,
    required this.nextBefore,
  }) : items = List.unmodifiable(items);
  final int chatId;
  final List<MobileMessage> items;
  final int? nextBefore;
}

/// Active-session bearer boundary only. A future secure storage implementation
/// requires a separate security review; no plaintext persistence is provided.
/// Implementations must not log, expose in UI state, or reuse legacy tokens.
/// A store is single-adapter-owned and must clear synchronously.
abstract interface class MobileSessionBearerStore {
  String? read();
  void replace(String bearer);
  void clear();
}

/// Deliberately separate from writable ChatRepository. No send, approval,
/// global reads, refresh or account login. Callers must drop all retained
/// transcript data when session invalidates or its chat list/grant changes.
abstract interface class MobileScopedReadRepository {
  MobileSession? get activeSession;
  Stream<void> get invalidations;
  Future<MobileSession> exchange(String enrollmentBearer);
  Future<MobileSession> verifySession();
  Future<List<MobileChat>> listChats();
  Future<MobileMessagePage> loadMessages({
    required int chatId,
    int? before,
    int limit = 60,
  });
  Future<void> revoke();
  void clearLocalSession();
}
