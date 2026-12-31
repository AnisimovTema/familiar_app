import 'package:familiar/shared/presentation/familiar_fields.dart';
import 'package:familiar/app/app.dart';
import 'package:familiar/features/auth/data/demo_auth_repository.dart';
import 'package:familiar/features/auth/data/demo_pin_protection_repository.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/auth_fixtures.dart';

Finder _key(String value) => find.byKey(Key(value));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _login(WidgetTester tester) async {
  await tester.enterText(_key('authUsername'), 'fixture-user');
  await tester.enterText(_key('authPassword'), 'synthetic-only');
  await _tap(tester, 'authSubmit');
}

Iterable<MethodCall> _finishes(WidgetTester tester) => tester.testTextInput.log
    .where((call) => call.method == 'TextInput.finishAutofillContext');

Future<void> _pin(WidgetTester tester, String pin) async {
  await tester.enterText(_key('authPin'), pin);
  await _tap(tester, 'authPinSubmit');
}

void main() {
  testWidgets(
    'native autofill hints and failed sign-in never request password save',
    (tester) async {
      await tester.pumpWidget(FamiliarApp(repository: DemoChatRepository()));
      await tester.pumpAndSettle();
      expect(find.byType(AutofillGroup), findsOneWidget);
      final username = tester.widget<FamiliarFormField>(_key('authUsername'));
      final password = tester.widget<FamiliarFormField>(_key('authPassword'));
      // TextField is the actual autofill client underneath TextFormField.
      final userField = tester.widget<TextField>(
        find.descendant(
          of: _key('authUsername'),
          matching: find.byType(TextField),
        ),
      );
      final passField = tester.widget<TextField>(
        find.descendant(
          of: _key('authPassword'),
          matching: find.byType(TextField),
        ),
      );
      expect(userField.autofillHints, const [AutofillHints.username]);
      expect(passField.autofillHints, const [AutofillHints.password]);
      expect(passField.obscureText, isTrue);
      expect(username.controller, isNotNull);
      expect(password.controller, isNotNull);
      await _tap(tester, 'authSubmit');
      expect(find.text('Enter a username'), findsOneWidget);
      expect(find.text('Enter a password'), findsOneWidget);
      tester.testTextInput.log.clear();
      await _login(tester);
      expect(find.text('Account sign-in is unavailable.'), findsOneWidget);
      expect(
        tester.widget<FamiliarFormField>(_key('authPassword')).controller!.text,
        isEmpty,
      );
      expect(
        _finishes(tester).where((call) => call.arguments == true),
        isEmpty,
      );
      expect(_finishes(tester).any((call) => call.arguments == false), isTrue);
      expect(_key('chatInput'), findsNothing);
      await _tap(tester, 'authDemoEntry');
      expect(
        _finishes(tester).where((call) => call.arguments == true),
        isEmpty,
      );
      expect(find.text('Create PIN'), findsOneWidget);
    },
  );

  testWidgets(
    'verified synthetic owner fixture requests native autofill save once, never skips PIN',
    (tester) async {
      await tester.pumpWidget(
        FamiliarApp(
          repository: DemoChatRepository(),
          authRepository: VerifiedAuthFixture(),
          pinProtection: ProtectedPinFixture(),
        ),
      );
      await tester.pumpAndSettle();
      tester.testTextInput.log.clear();
      await _login(tester);
      expect(find.text('Create PIN'), findsOneWidget);
      expect(_key('authSkipDemoPin'), findsNothing);
      expect(
        _finishes(tester).where((call) => call.arguments == true),
        hasLength(1),
      );
      expect(_key('authPassword'), findsNothing);
      await _pin(tester, '123456');
      await _pin(tester, '123456');
      expect(_key('chatInput'), findsOneWidget);
      expect(
        _finishes(tester).where((call) => call.arguments == true),
        hasLength(1),
      );
    },
  );

  testWidgets('demo PIN confirmation, lock and actual UI reauth fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      FamiliarApp(
        repository: DemoChatRepository(),
        authRepository: DemoAuthRepository(),
        pinProtection: DemoPinProtectionRepository(),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'authDemoEntry');
    await _pin(tester, '123456');
    await _pin(tester, '123457');
    expect(find.text('PINs do not match. Start again.'), findsOneWidget);
    await _pin(tester, '123456');
    await _pin(tester, '123456');
    expect(_key('chatInput'), findsOneWidget);
    await tester.enterText(_key('chatInput'), 'retained demo');
    await tester.pump();
    await tester.tap(_key('chatSend'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const Key('nav:profile')));
    await tester.pumpAndSettle();
    await _tap(tester, 'authLockNow');
    expect(find.text('Familiar is locked'), findsOneWidget);
    expect(_key('chatInput'), findsNothing);
    await _pin(tester, '000000');
    expect(find.text('Incorrect PIN.'), findsOneWidget);
    await _tap(tester, 'authResetPin');
    expect(find.text('Reauthenticate'), findsOneWidget);
    await _tap(tester, 'authResetCancel');
    expect(find.text('Familiar is locked'), findsOneWidget);
    await _pin(tester, '123456');
    expect(find.text('retained demo'), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav:profile')));
    await tester.pumpAndSettle();
    await _tap(tester, 'authLockNow');
    await _tap(tester, 'authResetPin');
    await _tap(tester, 'authDemoReauth');
    expect(find.text('Create PIN'), findsOneWidget);
  });
}
