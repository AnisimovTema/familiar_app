import 'package:familiar/features/mobile_pairing/data/paired_chat_fixture_codec.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/mobile_scoped/domain/mobile_scoped_conversation_repository.dart';
import 'package:flutter_test/flutter_test.dart';

const intent = MobileTextTurnIntent(
  chatId: 12,
  clientId: 'synthetic-unique-identifier',
  text: 'fixture',
);
Map<String, dynamic> completed() => {
  'chat_id': 12,
  'client_id': intent.clientId,
  'state': 'completed',
  'created_at': 1700000000,
  'finished_at': 1700000001,
  'reply': 'synthetic plain text',
  'error': null,
  'mock': true,
  'actions_allowed': false,
};
Matcher get protocol => isA<PairingFailure>().having(
  (e) => e.kind,
  'kind',
  PairingFailureKind.protocol,
);
void main() {
  test('completed and pending exact fixture snapshot; no receipt or authority fields', () {
    final row = decodePairedTextFixtureSnapshot(completed(), intent);
    expect(row.reply, 'synthetic plain text');
    expect(row.terminal, true);
    expect(row.actionsAllowed, false);
    final pending = completed()
      ..addAll({'state': 'pending', 'finished_at': null, 'reply': null});
    final p = decodePairedTextFixtureSnapshot(pending, intent);
    expect(p.terminal, false);
    expect(p.reply, isNull);
    expect(
      () => decodePairedTextFixtureSnapshot(
        completed(),
        intent,
        expectedCreatedAt: DateTime.utc(2020),
      ),
      throwsA(protocol),
    );
  });
  test(
    'nonmock, action-enabled, foreign, malformed, unknown terminal state deny',
    () {
      final mutations = <Map<String, dynamic>>[
        {'mock': false},
        {'actions_allowed': true},
        {'chat_id': 13},
        {'client_id': 'other'},
        {'state': 'discarded'},
        {'finished_at': 1699999999},
        {'reply': null},
        {'reply': '\u0000'},
        {'error': 'unsafe_reply'},
        {'receipt': true},
        {'state': 'pending'},
        {'created_at': 1.5},
      ];
      for (final m in mutations) {
        expect(
          () => decodePairedTextFixtureSnapshot(completed()..addAll(m), intent),
          throwsA(protocol),
          reason: m.keys.single,
        );
      }
    },
  );
  test('strict Unicode and bounded fixture text', () {
    expect(validPairedFixtureText('  ', 3000), false);
    expect(validPairedFixtureText('one\u0000two', 3000), false);
    expect(validPairedFixtureText(String.fromCharCode(0xD800), 3000), false);
    expect(validPairedFixtureText('🌱' * 3000, 3000), true);
    expect(validPairedFixtureText('🌱' * 3001, 3000), false);
  });
}
