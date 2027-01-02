import 'package:familiar/features/incoming_call/domain/call_decision_outbox.dart';
import 'package:familiar/features/incoming_call/domain/incoming_call_review.dart';

import 'runtime_settings_widget_test.dart' show openSettings;
import 'workspace_widget_test.dart' show enter, size, tap;

import 'package:familiar/features/incoming_call/domain/incoming_notification_status.dart';
import 'package:familiar/features/incoming_call/presentation/incoming_notification_status_panel.dart';
import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> show(
  WidgetTester tester,
  IncomingNotificationStatus status, {
  String language = 'en',
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      supportedLocales: const [Locale('en'), Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [IncomingNotificationStatusPanel(status: status)],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'actual profile runtime route demo choice resets on close; other statuses stay unavailable',
    (tester) async {
      size(tester, const Size(390, 844));
      await enter(tester);
      await openSettings(tester);
      await tap(tester, 'incomingNotificationDemoChoice');
      expect(find.text('Requested · not active'), findsOneWidget);
      expect(find.text('Not checked'), findsOneWidget);
      expect(find.text('Not configured'), findsOneWidget);
      expect(find.text('Not connected'), findsOneWidget);
      expect(find.text('No decision'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'profileRuntimeSettings');
      expect(find.text('Not set up'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'fixture recorded decision remains distinct from audio and availability',
    (tester) async {
      await show(
        tester,
        const IncomingNotificationStatus(
          review: IncomingCallReviewPhase.draftPrepared,
          decision: CallIntentStatus.recordedByCore,
        ),
      );
      expect(find.text('Local decision draft'), findsOneWidget);
      expect(find.text('Decision recorded; no call confirmed'), findsOneWidget);
      expect(find.text('Not connected'), findsOneWidget);
      expect(
        find.text('Incoming calls are not available yet.'),
        findsOneWidget,
      );
    },
  );
  testWidgets('default is truthful and noninteractive', (tester) async {
    await show(tester, const IncomingNotificationStatus());
    expect(find.text('Not set up'), findsOneWidget);
    expect(find.text('Not checked'), findsOneWidget);
    expect(find.text('Not configured'), findsOneWidget);
    expect(find.text('Incoming calls are not available yet.'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    for (final tile in tester.widgetList<FamiliarTile>(
      find.byType(FamiliarTile),
    )) {
      expect(tile.onTap, isNull);
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'off and offline are distinct even with permitted notifications',
    (tester) async {
      await show(
        tester,
        const IncomingNotificationStatus(
          preference: IncomingNotificationPreference.off,
          permission: IncomingNotificationPermission.authorized,
          provider: IncomingNotificationProvider.offline,
        ),
      );
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('Allowed'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(
        find.text('Incoming calls are not available yet.'),
        findsOneWidget,
      );
    },
  );
  testWidgets('permission does not prove delivery, localized dark theme', (
    tester,
  ) async {
    await show(
      tester,
      const IncomingNotificationStatus(
        preference: IncomingNotificationPreference.requested,
        permission: IncomingNotificationPermission.authorized,
        provider: IncomingNotificationProvider.unverified,
      ),
      language: 'ru',
      brightness: Brightness.dark,
    );
    expect(find.text('Запрошены · не активны'), findsOneWidget);
    expect(find.text('Разрешено'), findsOneWidget);
    expect(find.text('Регистрация не подтверждена'), findsOneWidget);
    expect(find.text('Входящие звонки пока недоступны.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('denied and unknown provider are not conflated', (tester) async {
    await show(
      tester,
      const IncomingNotificationStatus(
        preference: IncomingNotificationPreference.requested,
        permission: IncomingNotificationPermission.denied,
        provider: IncomingNotificationProvider.unknown,
      ),
    );
    expect(find.text('Not allowed'), findsOneWidget);
    expect(find.text('Not checked'), findsOneWidget);
    expect(find.text('Incoming calls are not available yet.'), findsOneWidget);
  });
}
