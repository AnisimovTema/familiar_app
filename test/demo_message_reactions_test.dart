import 'dart:ui' show SemanticsAction;

import 'package:familiar/app/app.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/features/chat/domain/chat_repository.dart';
import 'package:familiar/features/chat/presentation/chat_bloc.dart';
import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'appearance_widget_test.dart' show key, tap, viewport, start;
import 'support/auth_fixtures.dart';
import 'outgoing_receipt_test.dart' show NoAckRepository;

Future<void> send(ChatBloc bloc) async {
  final complete = bloc.stream.firstWhere(
    (s) => !s.isSending && s.messages.length == 2,
  );
  bloc.add(const ChatSubmitted('Synthetic note'));
  await complete;
}

ChatDemoReactionSelected choice(
  ChatBloc bloc,
  ChatMessage message,
  int revision,
  DemoReactionAuthor author,
  DemoReactionEmoji? emoji, {
  String? chatId,
}) => ChatDemoReactionSelected(
  chatId: chatId ?? bloc.chatId,
  message: message,
  expectedRevision: revision,
  author: author,
  emoji: emoji,
);

Future<void> settleEvents() => Future<void>.delayed(Duration.zero);

void main() {
  test('default unavailable; exact stable final IDs only, owner and fixture independent, stale and foreign denied', () async {
    final disabled = ChatBloc(DemoChatRepository());
    final a = ChatBloc(
      DemoChatRepository(),
      chatId: 'demo-a',
      enableDemoReactions: true,
    );
    final b = ChatBloc(
      DemoChatRepository(),
      chatId: 'demo-b',
      enableDemoReactions: true,
    );
    addTearDown(disabled.close);
    addTearDown(a.close);
    addTearDown(b.close);
    final inFlight = a.stream.firstWhere(
      (s) => s.isSending && s.messages.isNotEmpty,
    );
    final complete = a.stream.firstWhere(
      (s) => !s.isSending && s.messages.length == 2,
    );
    a.add(const ChatSubmitted('Synthetic note'));
    final pending = await inFlight;
    a.add(
      choice(
        a,
        pending.messages.first,
        0,
        DemoReactionAuthor.owner,
        DemoReactionEmoji.like,
      ),
    );
    await settleEvents();
    expect(a.state.demoReactions, isEmpty);
    await complete;
    await Future.wait([send(disabled), send(b)]);
    expect(disabled.state.demoReactions, isEmpty);
    final row = a.state.messages.last;
    final user = a.state.messages.first;
    final forged = ChatMessage(id: row.id, role: row.role, text: row.text);
    a.add(
      choice(a, forged, 0, DemoReactionAuthor.owner, DemoReactionEmoji.like),
    );
    a.add(
      choice(
        a,
        b.state.messages.last,
        0,
        DemoReactionAuthor.owner,
        DemoReactionEmoji.like,
      ),
    );
    a.add(
      choice(
        a,
        row,
        0,
        DemoReactionAuthor.owner,
        DemoReactionEmoji.like,
        chatId: b.chatId,
      ),
    );
    a.add(
      choice(
        a,
        pending.messages.first,
        0,
        DemoReactionAuthor.owner,
        DemoReactionEmoji.like,
      ),
    );
    await settleEvents();
    expect(a.state.demoReactions[row.id]!.revision, 0);
    expect(a.state.demoReactions[user.id]!.revision, 0);
    a.add(choice(a, row, 0, DemoReactionAuthor.owner, DemoReactionEmoji.like));
    await settleEvents();
    a.add(
      choice(
        a,
        row,
        1,
        DemoReactionAuthor.assistantFixture,
        DemoReactionEmoji.heart,
      ),
    );
    await settleEvents();
    a.add(choice(a, row, 2, DemoReactionAuthor.owner, DemoReactionEmoji.sad));
    await settleEvents();
    a.add(
      choice(a, row, 2, DemoReactionAuthor.assistantFixture, null),
    ); // stale CAS
    await settleEvents();
    final view = a.state.demoReactions[row.id]!;
    expect(view.owner, DemoReactionEmoji.sad);
    expect(view.assistantFixture, DemoReactionEmoji.heart);
    expect(view.revision, 3);
    expect(a.state.demoReactions[user.id]!.revision, 0);
    expect(b.state.demoReactions.values.every((v) => v.revision == 0), isTrue);
    a.add(choice(a, row, 3, DemoReactionAuthor.owner, null));
    await settleEvents();
    expect(a.state.demoReactions[row.id]!.owner, isNull);
    expect(
      a.state.demoReactions[row.id]!.assistantFixture,
      DemoReactionEmoji.heart,
    );
    expect(a.state.messages.last.text, row.text);
    expect(a.state.proposals, isEmpty);
  });

  for (final owner in [true, false]) {
    testWidgets(
      'no reaction controls for ${owner ? 'owner fixture' : 'unknown personal transport'}',
      (t) async {
        viewport(t, const Size(390, 844));
        await t.pumpWidget(
          FamiliarApp(
            repository: owner
                ? DemoChatRepository()
                : NoAckRepository(accepted: true),
            authRepository: owner ? VerifiedAuthFixture() : null,
            pinProtection: owner ? ProtectedPinFixture() : null,
          ),
        );
        await t.pumpAndSettle();
        if (owner) {
          await t.enterText(key('authUsername'), 'fixture-user');
          await t.enterText(key('authPassword'), 'synthetic-only');
          await tap(t, 'authSubmit');
          await t.enterText(key('authPin'), '123456');
          await tap(t, 'authPinSubmit');
          await t.enterText(key('authPin'), '123456');
          await tap(t, 'authPinSubmit');
        } else {
          await tap(t, 'authDemoEntry');
          await tap(t, 'authSkipDemoPin');
        }
        await tap(t, 'nav:chat');
        final bloc = t.element(key('chatInput')).read<ChatBloc>();
        await t.enterText(key('chatInput'), 'Synthetic note');
        await tap(t, 'chatSend');
        await t.pump(const Duration(milliseconds: 200));
        await t.pumpAndSettle();
        expect(bloc.state.messages, isNotEmpty);
        expect(bloc.state.demoReactions, isEmpty);
        expect(
          key('reactionOpen:${bloc.state.messages.last.id}'),
          findsNothing,
        );
        expect(t.takeException(), isNull);
      },
    );
  }

  for (final (size, scale, locale, brightness) in [
    (const Size(390, 844), 1.0, const Locale('en'), Brightness.light),
    (const Size(320, 640), 1.5, const Locale('ru'), Brightness.dark),
  ]) {
    testWidgets(
      'actual demo chat author reactions and stale scope at ${size.width}',
      (t) async {
        viewport(t, size);
        final d = t.platformDispatcher;
        d.localesTestValue = [locale];
        d.textScaleFactorTestValue = scale;
        d.platformBrightnessTestValue = brightness;
        addTearDown(d.clearLocalesTestValue);
        addTearDown(d.clearTextScaleFactorTestValue);
        addTearDown(d.clearPlatformBrightnessTestValue);
        await start(t);
        await tap(t, 'nav:chat');
        final bloc = t.element(key('chatInput')).read<ChatBloc>();
        await t.enterText(key('chatInput'), 'Synthetic note');
        await tap(t, 'chatSend');
        await t.pump(const Duration(milliseconds: 200));
        await t.pumpAndSettle();
        final id = bloc.state.messages.last.id;
        final userId = bloc.state.messages.first.id;
        await t.ensureVisible(key('reactionOpen:$id'));
        await t.pumpAndSettle();
        final like = 'reaction:$id:owner:like';
        if (size.width == 390) {
          final handle = t.ensureSemantics();
          final node = t.getSemantics(key('reactionOpen:$id'));
          expect(
            node.getSemanticsData().hasAction(SemanticsAction.longPress),
            isTrue,
          );
          node.owner!.performAction(node.id, SemanticsAction.longPress);
          await t.pumpAndSettle();
          expect(key(like), findsOneWidget);
          Focus.of(t.element(key('reactionOpen:$id'))).requestFocus();
          await t.pumpAndSettle();
          await t.sendKeyEvent(LogicalKeyboardKey.enter);
          await t.pumpAndSettle();
          expect(key(like), findsNothing);
          handle.dispose();
        }
        await t.longPress(key('reactionOpen:$id'));
        await t.pumpAndSettle();
        expect(t.getSize(key(like)).height, greaterThanOrEqualTo(48));
        await tap(t, like);
        await tap(t, 'reaction:$id:assistantFixture:heart');
        await tap(t, 'reaction:$id:owner:sad');
        expect(bloc.state.demoReactions[id]!.owner, DemoReactionEmoji.sad);
        expect(
          bloc.state.demoReactions[id]!.assistantFixture,
          DemoReactionEmoji.heart,
        );
        expect(bloc.state.demoReactions[userId]!.owner, isNull);
        await tap(t, 'reactionRemove:$id:owner');
        expect(bloc.state.demoReactions[id]!.owner, isNull);
        final oldTap = t.widget<FamiliarPressable>(key(like)).onPressed!;
        await tap(t, 'workspaceOpen');
        await tap(t, 'workspaceToggle:demo-project-library');
        await tap(t, 'workspaceChat:demo-library-reading');
        oldTap();
        await t.pumpAndSettle();
        expect(bloc.state.demoReactions[id]!.owner, isNull);
        await tap(t, 'workspaceOpen');
        await tap(t, 'workspaceChat:demo-personal');
        expect(
          bloc.state.demoReactions[id]!.assistantFixture,
          DemoReactionEmoji.heart,
        );
        oldTap();
        await t.pumpAndSettle();
        expect(bloc.state.demoReactions[id]!.owner, isNull);
        await t.ensureVisible(key('reactionOpen:$id'));
        await t.pumpAndSettle();
        await t.longPress(key('reactionOpen:$id'));
        await t.pumpAndSettle();
        await tap(t, like);
        expect(bloc.state.demoReactions[id]!.owner, DemoReactionEmoji.like);
        final oldAgain = t
            .widget<FamiliarPressable>(key('reaction:$id:owner:heart'))
            .onPressed!;
        await tap(t, 'nav:profile');
        oldAgain();
        await t.pumpAndSettle();
        expect(bloc.state.demoReactions[id]!.owner, DemoReactionEmoji.like);
        await tap(t, 'authProfileSignOut');
        await tap(t, 'authDemoEntry');
        await tap(t, 'authSkipDemoPin');
        oldAgain();
        await t.pumpAndSettle();
        await tap(t, 'nav:chat');
        final next = t.element(key('chatInput')).read<ChatBloc>();
        expect(next.state.demoReactions, isEmpty);
        expect(t.takeException(), isNull);
      },
    );
  }
}
