part of 'mobile_pairing_fixture_client.dart';

enum _PairedTextPhase { prepared, uncertain, pending, terminal }

class _PairedTextRecord {
  _PairedTextRecord(this.intent, this.epoch);
  final MobileTextTurnIntent intent;
  final int epoch;
  _PairedTextPhase phase = _PairedTextPhase.prepared;
  DateTime? lastContact, created;
}

/// Strict v0.5 mock ledger. No automatic POST replay, production text mode,
/// history insertion, action capability or recipient acknowledgement.
class _PairedTextFixtureLedger {
  final _capabilities = <int>{};
  final _records = <String, _PairedTextRecord>{};

  void clear() {
    _capabilities.clear();
    _records.clear();
  }

  void removeChat(int id) {
    _capabilities.remove(id);
    _records.removeWhere((_, r) => r.intent.chatId == id);
  }

  void retainChats(Set<int> ids) {
    _capabilities.retainAll(ids);
    _records.removeWhere((_, r) => !ids.contains(r.intent.chatId));
  }

  void setCapability(int id, bool allowed) {
    if (allowed) {
      _capabilities.add(id);
    } else {
      removeChat(id);
    }
  }

  void _require(MobilePairingFixtureClient client, int chatId) {
    client._requireChat(chatId);
    if (!client.textFixtureEnabled ||
        !_capabilities.contains(chatId) ||
        !client._remainingConverse.contains(chatId)) {
      throw const PairingFailure(PairingFailureKind.forbidden);
    }
    if (client._exchangeBusy ||
        client._revoking ||
        client._readTicket != null) {
      throw const PairingFailure(PairingFailureKind.busy);
    }
  }

  MobileTextTurnIntent prepare(
    MobilePairingFixtureClient client,
    int chatId,
    String text,
  ) {
    _require(client, chatId);
    if (!validPairedFixtureText(text, 3000) || _records.length >= 100) {
      throw const PairingFailure(PairingFailureKind.invalidRequest);
    }
    var id = newChatClientId();
    while (_records.containsKey(id)) {
      id = newChatClientId();
    }
    if (utf8.encode(jsonEncode({'client_id': id, 'text': text})).length >
        16384) {
      throw const PairingFailure(PairingFailureKind.invalidRequest);
    }
    final intent = MobileTextTurnIntent(
      chatId: chatId,
      clientId: id,
      text: text,
    );
    _records[id] = _PairedTextRecord(intent, client._epoch);
    return intent;
  }

  Future<MobileTextTurnSnapshot> contact(
    MobilePairingFixtureClient client,
    MobileTextTurnIntent intent, {
    required bool submit,
  }) async {
    _require(client, intent.chatId);
    final record = _records[intent.clientId];
    if (record == null ||
        !identical(record.intent, intent) ||
        record.epoch != client._epoch ||
        (submit
            ? record.phase != _PairedTextPhase.prepared
            : record.phase != _PairedTextPhase.pending &&
                  record.phase != _PairedTextPhase.uncertain)) {
      throw const PairingFailure(PairingFailureKind.forbidden);
    }
    final now = client._clock();
    if (record.lastContact != null &&
        now.difference(record.lastContact!) < const Duration(seconds: 1)) {
      throw const PairingFailure(PairingFailureKind.rateLimited);
    }
    final ticket = Object(), bearer = client._bearer(), epoch = client._epoch;
    client._readTicket = ticket;
    record.lastContact = now;
    if (submit) record.phase = _PairedTextPhase.uncertain;
    try {
      final data = await client._wire(
        submit ? 'POST' : 'GET',
        [
          'chats',
          '${intent.chatId}',
          'conversation',
          'turns',
          if (!submit) intent.clientId,
        ],
        bearer,
        jsonBody: submit
            ? {'client_id': intent.clientId, 'text': intent.text}
            : null,
        conversationSnapshot: true,
      );
      client._requireEpoch(epoch);
      client._requireSession();
      if (!_capabilities.contains(intent.chatId) ||
          !identical(_records[intent.clientId], record)) {
        throw const PairingFailure(PairingFailureKind.unauthorized);
      }
      return _parse(data, record);
    } on PairingFailure catch (failure) {
      client._requireEpoch(epoch);
      if (failure.kind == PairingFailureKind.unauthorized ||
          failure.kind == PairingFailureKind.protocol) {
        client.clearLocalSession();
      } else if (failure.kind == PairingFailureKind.forbidden ||
          failure.kind == PairingFailureKind.notFound) {
        removeChat(intent.chatId);
        client._remainingConverse.remove(intent.chatId);
        client._invalidations.add(null);
      } else if (failure.kind != PairingFailureKind.network &&
          failure.kind != PairingFailureKind.timeout &&
          failure.kind != PairingFailureKind.unavailable &&
          !(failure.kind == PairingFailureKind.rateLimited && !submit)) {
        record.phase = _PairedTextPhase.terminal;
      }
      rethrow;
    } finally {
      if (identical(client._readTicket, ticket)) client._readTicket = null;
    }
  }

  MobileTextTurnSnapshot _parse(
    Map<String, dynamic> data,
    _PairedTextRecord record,
  ) {
    final snapshot = decodePairedTextFixtureSnapshot(
      data,
      record.intent,
      expectedCreatedAt: record.created,
    );
    record.created = snapshot.createdAt;
    record.phase = snapshot.terminal
        ? _PairedTextPhase.terminal
        : _PairedTextPhase.pending;
    return snapshot;
  }
}
