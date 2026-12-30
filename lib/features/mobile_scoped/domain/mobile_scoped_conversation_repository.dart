import '../../chat/domain/chat_repository.dart';

enum MobileTextTurnState { pending, completed, failed }

enum MobileTextTurnError { timeout, transportFailed, invalidReply, interrupted }

enum MobileConversationErrorCode {
  unauthorized,
  converseNotGranted,
  forbidden,
  mobileLocalOnly,
  notFound,
  clientIdConflict,
  conversationBusy,
  unexpectedBody,
  unsupportedMediaType,
  validation,
  rateLimit,
  turnQuota,
  authUnavailable,
  unknown,
}

class MobileConversationFailure extends ChatFailure {
  const MobileConversationFailure(
    super.kind, {
    required this.code,
    super.statusCode,
    super.retryAfter,
    super.canRetrySameRequest,
  });
  final MobileConversationErrorCode code;
}

class MobileConversationCapability {
  const MobileConversationCapability({
    required this.chatId,
    required this.canConverse,
    required this.maxTextChars,
  });
  final int chatId;
  final bool canConverse;
  final int maxTextChars;
  bool get mock => true;
  bool get actionsAllowed => false;
}

/// Issued by prepareTurn and registered in the current repository/session.
/// An equal-looking or caller-constructed intent cannot be submitted. Text
/// remains exact UTF-8 input; never log it or persist it in this fixture seam.
class MobileTextTurnIntent {
  const MobileTextTurnIntent({
    required this.chatId,
    required this.clientId,
    required this.text,
  });
  final int chatId;
  final String clientId;
  final String text;
}

class MobileTextTurnSnapshot {
  const MobileTextTurnSnapshot({
    required this.chatId,
    required this.clientId,
    required this.state,
    required this.createdAt,
    required this.finishedAt,
    required this.reply,
    required this.error,
  });
  final int chatId;
  final String clientId;
  final MobileTextTurnState state;
  final DateTime createdAt;
  final DateTime? finishedAt;
  final String? reply;
  final MobileTextTurnError? error;
  bool get mock => true;
  bool get actionsAllowed => false;
  bool get terminal => state != MobileTextTurnState.pending;
}

/// Separately opted-in mock-only text capability; not ChatRepository. No
/// action/approval/legacy endpoints, history merge, or automatic POST replay.
abstract interface class MobileScopedConversationRepository {
  Future<MobileConversationCapability> discoverConversation({
    required int chatId,
  });
  MobileTextTurnIntent prepareTurn({required int chatId, required String text});
  Future<MobileTextTurnSnapshot> submitTurn(MobileTextTurnIntent intent);
  Future<MobileTextTurnSnapshot> recoverUncertainDelivery(
    MobileTextTurnIntent intent,
  );
  Future<MobileTextTurnSnapshot> pollTurn(MobileTextTurnIntent intent);
}
