import '../../mobile_scoped/domain/mobile_scoped_conversation_repository.dart';
import '../domain/mobile_pairing.dart';

Never _protocol() => throw const PairingFailure(PairingFailureKind.protocol);

bool validPairedFixtureText(String value, int maximum) {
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

/// Exact mock-only snapshot decoder. It has no transport or authority.
MobileTextTurnSnapshot decodePairedTextFixtureSnapshot(
  Map<String, dynamic> data,
  MobileTextTurnIntent expected, {
  DateTime? expectedCreatedAt,
}) {
  const keys = {
    'chat_id',
    'client_id',
    'state',
    'created_at',
    'finished_at',
    'reply',
    'error',
    'mock',
    'actions_allowed',
  };
  if (data.length != keys.length || !data.keys.every(keys.contains)) {
    _protocol();
  }
  if (data['chat_id'] != expected.chatId ||
      data['chat_id'] is! int ||
      data['client_id'] != expected.clientId ||
      data['mock'] != true ||
      data['actions_allowed'] != false) {
    _protocol();
  }
  final created = _unix(data['created_at']);
  if (expectedCreatedAt != null && expectedCreatedAt != created) {
    _protocol();
  }
  final state = switch (data['state']) {
    'pending' => MobileTextTurnState.pending,
    'completed' => MobileTextTurnState.completed,
    'failed' => MobileTextTurnState.failed,
    _ => _protocol(),
  };
  final finished = data['finished_at'] == null
      ? null
      : _unix(data['finished_at']);
  final reply = data['reply'], error = data['error'];
  MobileTextTurnError? typedError;
  if (state == MobileTextTurnState.pending) {
    if (finished != null || reply != null || error != null) {
      _protocol();
    }
  } else {
    if (finished == null || finished.isBefore(created)) {
      _protocol();
    }
    if (state == MobileTextTurnState.completed) {
      if (reply is! String ||
          !validPairedFixtureText(reply, 4000) ||
          error != null) {
        _protocol();
      }
    } else {
      if (reply != null) _protocol();
      typedError = switch (error) {
        'timeout' => MobileTextTurnError.timeout,
        'transport_failed' => MobileTextTurnError.transportFailed,
        'invalid_reply' => MobileTextTurnError.invalidReply,
        'interrupted' => MobileTextTurnError.interrupted,
        _ => _protocol(),
      };
    }
  }
  return MobileTextTurnSnapshot(
    chatId: expected.chatId,
    clientId: expected.clientId,
    state: state,
    createdAt: created,
    finishedAt: finished,
    reply: reply as String?,
    error: typedError,
  );
}

DateTime _unix(Object? value) {
  if (value is! int || value <= 0 || value > 253402300799) {
    _protocol();
  }
  return DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true);
}
