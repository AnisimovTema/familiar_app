import 'package:familiar/app/app.dart';
import 'package:familiar/app/build_config.dart';
import 'package:familiar/app/build_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const protocol = FamiliarBuildConfig.expectedProtocol;
  test(
    'legacy no flavor and explicit demo only permit offline composition',
    () {
      for (final c in [
        FamiliarBuildConfig.parse(),
        FamiliarBuildConfig.parse(nativeFlavor: 'demo'),
        FamiliarBuildConfig.parse(nativeFlavor: 'demo', declaredFlavor: 'demo'),
      ]) {
        expect(c.offlineDemo, isTrue);
        expect(buildFamiliarEntry(c), isA<FamiliarApp>());
      }
    },
  );
  test('invalid or conflicting flavors never create demo', () {
    for (final c in [
      FamiliarBuildConfig.parse(nativeFlavor: 'prod'),
      FamiliarBuildConfig.parse(
        nativeFlavor: 'preprod',
        declaredFlavor: 'demo',
      ),
      FamiliarBuildConfig.parse(nativeFlavor: 'demo', declaredFlavor: 'prod'),
      FamiliarBuildConfig.parse(nativeFlavor: 'unknown'),
      FamiliarBuildConfig.parse(declaredFlavor: 'DEV'),
      FamiliarBuildConfig.parse(
        declaredFlavor: 'demo',
        origin: 'https://x.test',
      ),
    ]) {
      expect(c.offlineDemo, isFalse);
      expect(c.issue, isNot(BuildConfigIssue.none));
      expect(buildFamiliarEntry(c), isNot(isA<FamiliarApp>()));
    }
  });
  test('both explicit targets require a protocol and valid HTTPS origin', () {
    for (final flavor in ['preprod', 'prod']) {
      for (final origin in [
        '',
        'http://example.test',
        'https://user:secret@example.test',
        'https://example.test/path',
        'https://example.test?token=secret',
        'https://example.test#fragment',
        'https://example.test:0',
        'https://example.test:99999',
        'https://example.test:invalid',
        'https://example.test%2fother',
        'https://example.test\\other',
        'https://example.test ',
      ]) {
        final c = FamiliarBuildConfig.parse(
          nativeFlavor: flavor,
          declaredFlavor: flavor,
          origin: origin,
          protocol: protocol,
        );
        expect(c.issue, BuildConfigIssue.endpoint, reason: origin);
        expect(c.offlineDemo, isFalse);
      }
      expect(
        FamiliarBuildConfig.parse(
          declaredFlavor: flavor,
          origin: 'https://example.test',
        ).issue,
        BuildConfigIssue.protocol,
      );
      for (final origin in [
        'https://example.test',
        'https://example.test:8443/',
      ]) {
        final c = FamiliarBuildConfig.parse(
          nativeFlavor: flavor,
          declaredFlavor: flavor,
          origin: origin,
          protocol: protocol,
        );
        expect(c.issue, BuildConfigIssue.none);
        expect(c.offlineDemo, isFalse);
        expect(buildFamiliarEntry(c), isNot(isA<FamiliarApp>()));
      }
    }
  });
  testWidgets('valid prod remains visibly blocked, no demo/auth fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildFamiliarEntry(
        FamiliarBuildConfig.parse(
          nativeFlavor: 'prod',
          declaredFlavor: 'prod',
          origin: 'https://example.test',
          protocol: protocol,
        ),
      ),
    );
    expect(find.text('Not connected'), findsOneWidget);
    expect(find.textContaining('Secure connection'), findsOneWidget);
    expect(find.byType(FamiliarApp), findsNothing);
    expect(find.textContaining('example.test'), findsNothing);
  });
  testWidgets(
    'invalid secret-bearing input never appears in Russian blocked UI',
    (tester) async {
      tester.binding.platformDispatcher.localesTestValue = const [Locale('ru')];
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(
        buildFamiliarEntry(
          FamiliarBuildConfig.parse(
            nativeFlavor: 'preprod',
            declaredFlavor: 'preprod',
            origin: 'https://user:secret@example.test',
            protocol: protocol,
          ),
        ),
      );
      expect(find.text('Нет подключения'), findsOneWidget);
      expect(find.textContaining('HTTPS'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
      expect(find.byType(FamiliarApp), findsNothing);
    },
  );
}
