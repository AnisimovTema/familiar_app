import 'dart:async';

import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/chat/domain/chat_repository.dart';
import 'package:familiar/features/mobile_pairing/domain/mobile_pairing.dart';
import 'package:familiar/features/mobile_pairing/presentation/paired_chat_lab_bloc.dart';
import 'package:familiar/features/mobile_scoped/domain/mobile_scoped_conversation_repository.dart';
import 'package:familiar/features/mobile_scoped/domain/mobile_scoped_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workspace_widget_test.dart' show key, size, tap;

class _Fixture implements PairedChatFixtureRepository {
  PairedMobileSession? session = PairedMobileSession(
    deviceId: 'fixture',
    sessionId: 'fixture-session',
    generation: 1,
    expiresAt: DateTime.utc(2099),
  );
  final changes = StreamController<void>.broadcast();
  int reads = 0, sends = 0, polls = 0;
  bool uncertain = false;
  @override
  bool get textFixtureEnabled => true;
  bool get available => session != null;
  @override
  PairedMobileSession? get activeSession => session;
  @override
  Stream<void> get invalidations => changes.stream;
  @override
  void clearLocalSession() {
    if (session == null) return;
    session = null;
    changes.add(null);
  }

  @override
  Future<void> revoke() async => clearLocalSession();
  @override
  Future<PairedMobileSession> exchange(
    PairingEnrollment enrollment, {
    DeviceKeySigner signer = const UnavailableDeviceKeySigner(),
  }) => throw UnimplementedError();
  @override
  Future<PairedMobileSession> verifySession() async => session!;
  @override
  Future<List<MobileChat>> listChats() async => const [
    MobileChat(
      id: 1,
      title: 'Fixture writable',
      kind: MobileChatKind.chat,
      createdAt: '2026-01-01 00:00:00',
      lastMessage: 1,
    ),
    MobileChat(
      id: 2,
      title: 'Fixture readonly',
      kind: MobileChatKind.chat,
      createdAt: '2026-01-01 00:00:00',
      lastMessage: 2,
    ),
  ];
  @override
  Future<MobileMessagePage> loadMessages({
    required int chatId,
    int? before,
    int limit = 60,
  }) async {
    reads++;
    return MobileMessagePage(
      chatId: chatId,
      items: [
        MobileMessage(
          id: chatId,
          chatId: chatId,
          role: MessageRole.user,
          kind: MobileMessageKind.message,
          content: 'Stored fixture $chatId',
          state: ChatDeliveryState.complete,
          createdAt: '2026-01-01 00:00:00',
        ),
      ],
      nextBefore: null,
    );
  }

  @override
  Future<PairedConversationCapability> discoverConversation({
    required int chatId,
  }) async => PairedConversationCapability(
    chatId: chatId,
    canConverse: chatId == 1,
    mock: true,
  );
  @override
  MobileTextTurnIntent prepareTextTurn({
    required int chatId,
    required String text,
  }) => MobileTextTurnIntent(
    chatId: chatId,
    clientId: 'fixture-unique',
    text: text,
  );
  @override
  Future<MobileTextTurnSnapshot> submitTextTurn(
    MobileTextTurnIntent intent,
  ) async {
    sends++;
    if (uncertain) throw const PairingFailure(PairingFailureKind.timeout);
    return _result(intent);
  }

  @override
  Future<MobileTextTurnSnapshot> pollTextTurn(
    MobileTextTurnIntent intent,
  ) async {
    polls++;
    return _result(intent);
  }

  MobileTextTurnSnapshot _result(MobileTextTurnIntent intent) =>
      MobileTextTurnSnapshot(
        chatId: intent.chatId,
        clientId: intent.clientId,
        state: MobileTextTurnState.completed,
        createdAt: DateTime.utc(2026),
        finishedAt: DateTime.utc(2026),
        reply: 'Synthetic reply',
        error: null,
      );
}

Future<void> _enter(WidgetTester tester, {PairedChatLabAccess? access}) async {
  final app = FamiliarApp(repository: DemoChatRepository());
  await tester.pumpWidget(
    access == null ? app : RepositoryProvider.value(value: access, child: app),
  );
  await tester.pumpAndSettle();
  await tap(tester, 'authDemoEntry');
  await tap(tester, 'authSkipDemoPin');
  await tap(tester, 'nav:profile');
}

void main() {
  testWidgets('ordinary app has no paired lab entry', (tester) async {
    size(tester, const Size(390, 844));
    await _enter(tester);
    expect(key('profilePairedChatLab'), findsNothing);
  });
  testWidgets(
    'injected lab chat scope, read-only, explicit uncertain poll, no auto resend and lock disposal',
    (tester) async {
      size(tester, const Size(320, 640));
      tester.binding.platformDispatcher.localesTestValue = const [Locale('ru')];
      tester.binding.platformDispatcher.textScaleFactorTestValue = 1.5;
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      addTearDown(
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
      );
      addTearDown(
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      final fixture = _Fixture()..uncertain = true;
      addTearDown(fixture.changes.close);
      await _enter(tester, access: PairedChatLabAccess(fixture));
      await tap(tester, 'profilePairedChatLab');
      await tap(tester, 'pairedLabChat:2');
      expect(key('pairedLabHistory:2'), findsOneWidget);
      expect(key('pairedLabSend'), findsNothing);
      await tap(tester, 'pairedLabChat:1');
      expect(key('pairedLabHistory:1'), findsOneWidget);
      expect(key('pairedLabHistory:2'), findsNothing);
      await tester.ensureVisible(key('pairedLabInput'));
      await tester.pumpAndSettle();
      await tester.enterText(key('pairedLabInput'), 'synthetic input');
      await tap(tester, 'pairedLabSend');
      expect(key('pairedLabError'), findsOneWidget);
      expect(key('pairedLabPoll'), findsOneWidget);
      expect(fixture.sends, 1);
      expect(fixture.polls, 0);
      await tap(tester, 'pairedLabChat:2');
      expect(fixture.reads, 2);
      expect(fixture.sends, 1);
      await tap(tester, 'pairedLabPoll');
      expect(key('pairedLabReply'), findsOneWidget);
      expect(fixture.sends, 1);
      expect(fixture.polls, 1);
      expect(tester.takeException(), isNull);
      final routeBloc = tester
          .element(key('pairedLabReply'))
          .read<PairedChatLabBloc>();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(fixture.available, false);
      expect(routeBloc.state.revoked, true);
      expect(routeBloc.state.snapshot, isNull);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(key('pairedLabReply'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'unopened injected session cannot follow signout/new local demo identity',
    (tester) async {
      size(tester, const Size(390, 844));
      final fixture = _Fixture();
      addTearDown(fixture.changes.close);
      await _enter(tester, access: PairedChatLabAccess(fixture));
      await tap(tester, 'authProfileSignOut');
      expect(fixture.available, false);
      await tap(tester, 'authDemoEntry');
      await tap(tester, 'authSkipDemoPin');
      await tap(tester, 'nav:profile');
      await tap(tester, 'profilePairedChatLab');
      expect(key('pairedLabRevoked'), findsOneWidget);
      expect(fixture.reads, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
