import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:familiar/app/app.dart';
import 'package:familiar/app/build_config.dart';
import 'package:familiar/app/build_entry.dart';
import 'package:familiar/features/appearance/data/appearance_store.dart';
import 'package:familiar/features/appearance/presentation/appearance_cubit.dart';
import 'package:familiar/features/chat/data/demo_chat_repository.dart';
import 'package:familiar/shared/presentation/familiar_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// These are exact locked transitive, endorsed plugin implementations. Test
// against the real public adapter / generated Pigeon seam, no extra runtime
// dependency or native hardware claims.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_android/shared_preferences_android.dart';
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:shared_preferences_android/src/messages_async.g.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_foundation/shared_preferences_foundation.dart';
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:shared_preferences_foundation/src/messages.g.dart' as ios;

// ignore: depend_on_referenced_packages
import 'package:shared_preferences_linux/shared_preferences_linux.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_linux/path_provider_linux.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'appearance_widget_test.dart' show key, tap, viewport, start, current;

class ControlledStore implements AppearanceStore {
  final reads = <Completer<AppearanceMode>>[];
  final writes = <(AppearanceMode, Completer<void>)>[];

  @override
  Future<AppearanceMode> read() {
    final result = Completer<AppearanceMode>();
    reads.add(result);
    return result.future;
  }

  @override
  Future<void> write(AppearanceMode mode) {
    final result = Completer<void>();
    writes.add((mode, result));
    return result.future;
  }
}

Future<void> settle() => Future<void>.delayed(Duration.zero);

class SyntheticSupportDirectory extends PathProviderLinux {
  SyntheticSupportDirectory(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('late load cannot override explicit System; writes serialize and coalesce latest', () async {
    final store = ControlledStore();
    final cubit = AppearanceCubit(store: store);
    expect(cubit.storageStatus.value, AppearanceStorageStatus.loading);
    expect(cubit.select(AppearanceMode.system), isTrue);
    expect(cubit.state, AppearanceMode.system);
    expect(cubit.storageStatus.value, AppearanceStorageStatus.saving);
    expect(store.writes, isEmpty);
    store.reads.single.complete(AppearanceMode.dark);
    await settle();
    expect(cubit.state, AppearanceMode.system);
    expect(store.writes.single.$1, AppearanceMode.system);
    cubit.select(AppearanceMode.light);
    cubit.select(AppearanceMode.dark);
    expect(store.writes, hasLength(1));
    expect(cubit.state, AppearanceMode.dark);
    store.writes.first.$2.complete();
    await settle();
    expect(store.writes.map((w) => w.$1), [
      AppearanceMode.system,
      AppearanceMode.dark,
    ]);
    expect(cubit.storageStatus.value, AppearanceStorageStatus.saving);
    store.writes.last.$2.complete();
    await settle();
    expect(cubit.storageStatus.value, AppearanceStorageStatus.ready);
    await cubit.close();
  });

  test('read and write failures truthful, retry explicit, stale failure cannot override next', () async {
    final store = ControlledStore();
    final cubit = AppearanceCubit(store: store);
    store.reads.single.completeError(StateError('synthetic'));
    await settle();
    expect(cubit.state, AppearanceMode.system);
    expect(cubit.storageStatus.value, AppearanceStorageStatus.readFailed);
    cubit.retry();
    expect(store.reads, hasLength(2));
    store.reads.last.complete(AppearanceMode.light);
    await settle();
    expect(cubit.state, AppearanceMode.light);
    expect(cubit.storageStatus.value, AppearanceStorageStatus.ready);
    cubit.select(AppearanceMode.dark);
    cubit.select(AppearanceMode.system);
    store.writes.first.$2.completeError(StateError('synthetic stale'));
    await settle();
    expect(cubit.state, AppearanceMode.system);
    expect(cubit.storageStatus.value, AppearanceStorageStatus.saving);
    store.writes.last.$2.completeError(StateError('synthetic current'));
    await settle();
    expect(cubit.storageStatus.value, AppearanceStorageStatus.writeFailed);
    expect(cubit.state, AppearanceMode.system);
    cubit.retry();
    expect(store.writes.last.$1, AppearanceMode.system);
    store.writes.last.$2.complete();
    await settle();
    expect(cubit.storageStatus.value, AppearanceStorageStatus.ready);
    await cubit.close();
  });

  test(
    'dispose rejects late load and queued write without further platform call',
    () async {
      final first = ControlledStore();
      final a = AppearanceCubit(store: first);
      a.select(AppearanceMode.dark);
      await a.close();
      first.reads.single.complete(AppearanceMode.light);
      await settle();
      expect(first.writes, isEmpty);
      expect(a.select(AppearanceMode.system), isFalse);

      final second = ControlledStore();
      final b = AppearanceCubit(store: second);
      second.reads.single.complete(AppearanceMode.system);
      await settle();
      b.select(AppearanceMode.dark);
      b.select(AppearanceMode.light);
      await b.close();
      second.writes.single.$2.completeError(StateError('synthetic late'));
      await settle();
      expect(second.writes, hasLength(1));
    },
  );

  test('real endorsed Linux plugin: exact synthetic disk bytes and fresh backend readback', () async {
    final tmp = await Directory.systemTemp.createTemp('appearance-fixture-');
    final previous = SharedPreferencesAsyncPlatform.instance;
    try {
      final file = File('${tmp.path}/shared_preferences.json');
      await file.writeAsString(jsonEncode({'unrelated-synthetic': 42}));
      void freshBackend() {
        SharedPreferencesAsyncPlatform.instance = SharedPreferencesAsyncLinux()
          ..pathProvider = SyntheticSupportDirectory(tmp.path);
      }

      freshBackend();
      final store = SharedPreferencesAppearanceStore();
      expect(await store.read(), AppearanceMode.system);
      await store.write(AppearanceMode.dark);
      expect(jsonDecode(await file.readAsString()), {
        'unrelated-synthetic': 42,
        SharedPreferencesAppearanceStore.key: 'dark',
      });
      // New real plugin instance and new app adapter, no shared cache.
      freshBackend();
      final reopened = SharedPreferencesAppearanceStore();
      expect(await reopened.read(), AppearanceMode.dark);
      await reopened.write(AppearanceMode.light);
      expect(jsonDecode(await file.readAsString()), {
        'unrelated-synthetic': 42,
        SharedPreferencesAppearanceStore.key: 'light',
      });
      await file.writeAsString(
        jsonEncode({
          'unrelated-synthetic': 42,
          SharedPreferencesAppearanceStore.key: 'unknown',
        }),
      );
      freshBackend();
      expect(
        await SharedPreferencesAppearanceStore().read(),
        AppearanceMode.system,
      );
    } finally {
      SharedPreferencesAsyncPlatform.instance = previous;
      await tmp.delete(recursive: true);
    }
  });

  testWidgets(
    'actual Android plugin Pigeon seam: one key, visible failure/retry, root restart and logout',
    (t) async {
      viewport(t, const Size(390, 844));
      final d = t.platformDispatcher;
      d.platformBrightnessTestValue = Brightness.light;
      addTearDown(d.clearPlatformBrightnessTestValue);
      final old = SharedPreferencesAsyncPlatform.instance;
      final api = SharedPreferencesAsyncApi(messageChannelSuffix: 'data_store');
      SharedPreferencesAsyncPlatform.instance = SharedPreferencesAsyncAndroid(
        dataStoreApi: api,
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const prefix =
          'dev.flutter.pigeon.shared_preferences_android.SharedPreferencesAsyncApi.';
      const codec = SharedPreferencesAsyncApi.pigeonChannelCodec;
      const readChannel = BasicMessageChannel<Object?>(
        '${prefix}getString.data_store',
        codec,
      );
      const writeChannel = BasicMessageChannel<Object?>(
        '${prefix}setString.data_store',
        codec,
      );
      String? value = 'light';
      bool failWrite = false;
      final reads = <String>[];
      final writes = <String>[];
      void checkArgs(List<Object?> a) {
        expect(a.first, SharedPreferencesAppearanceStore.key);
        final options = a.last as SharedPreferencesPigeonOptions;
        expect(options.useDataStore, true);
        expect(options.fileName, isNull);
      }

      messenger.setMockDecodedMessageHandler(readChannel, (message) async {
        final a = message! as List<Object?>;
        checkArgs(a);
        reads.add(a.first as String);
        return <Object?>[value];
      });
      messenger.setMockDecodedMessageHandler(writeChannel, (message) async {
        final a = message! as List<Object?>;
        checkArgs(a);
        writes.add(a[1] as String);
        if (failWrite) return <Object?>['fixture-failure', 'synthetic', null];
        value = a[1] as String;
        return <Object?>[null];
      });
      addTearDown(() {
        messenger.setMockDecodedMessageHandler(readChannel, null);
        messenger.setMockDecodedMessageHandler(writeChannel, null);
        SharedPreferencesAsyncPlatform.instance = old;
      });
      Future<void> enter() async {
        await t.pumpWidget(
          FamiliarApp(
            repository: DemoChatRepository(),
            appearanceStore: SharedPreferencesAppearanceStore(),
          ),
        );
        await t.pumpAndSettle();
        await tap(t, 'authDemoEntry');
        await tap(t, 'authSkipDemoPin');
        await tap(t, 'nav:profile');
      }

      await enter();
      expect(current(t), Brightness.light);
      expect(reads, hasLength(1));
      expect(writes, isEmpty);
      failWrite = true;
      await tap(t, 'appearance:dark');
      expect(current(t), Brightness.dark);
      expect(
        find.text('Save not confirmed. Theme applied for now.'),
        findsOneWidget,
      );
      final retry = t
          .widget<FamiliarTextButton>(key('appearanceStorageRetry'))
          .onPressed!;
      expect(value, 'light');
      failWrite = false;
      await tap(t, 'appearanceStorageRetry');
      expect(value, 'dark');
      expect(find.text('Device preference · not account'), findsOneWidget);
      expect(writes, ['dark', 'dark']);
      await tap(t, 'authProfileSignOut');
      retry(); // Stale route callback cannot access preferences.
      await t.pumpAndSettle();
      expect(writes, ['dark', 'dark']);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      await enter();
      expect(current(t), Brightness.dark);
      expect(reads, hasLength(2));
      expect(writes, ['dark', 'dark']);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'late load in actual app preserves active project and draft; System fallback session-only remains honest',
    (t) async {
      viewport(t, const Size(390, 844));
      final store = ControlledStore();
      await t.pumpWidget(
        FamiliarApp(repository: DemoChatRepository(), appearanceStore: store),
      );
      await t.pumpAndSettle();
      await tap(t, 'authDemoEntry');
      await tap(t, 'authSkipDemoPin');
      await tap(t, 'workspaceOpen');
      await tap(t, 'workspaceToggle:demo-project-library');
      await tap(t, 'workspaceChat:demo-library-reading');
      await t.enterText(key('chatInput'), 'Synthetic pending draft');
      await t.pump();
      await tap(t, 'nav:profile');
      await tap(t, 'appearance:dark');
      store.reads.single.complete(AppearanceMode.light);
      await t.pumpAndSettle();
      expect(current(t), Brightness.dark);
      expect(store.writes.single.$1, AppearanceMode.dark);
      store.writes.single.$2.complete();
      await t.pumpAndSettle();
      await tap(t, 'nav:chat');
      expect(key('activeChat:demo-library-reading'), findsOneWidget);
      expect(find.text('Synthetic pending draft'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      await start(t);
      await tap(t, 'nav:profile');
      expect(find.text('Until app restart · not saved'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  test(
    'actual iOS plugin Pigeon seam uses standard defaults and exact key only',
    () async {
      final old = SharedPreferencesAsyncPlatform.instance;
      final api = ios.UserDefaultsApi();
      SharedPreferencesAsyncPlatform.instance =
          SharedPreferencesAsyncFoundation(api: api);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const prefix =
          'dev.flutter.pigeon.shared_preferences_foundation.UserDefaultsApi.';
      const codec = ios.UserDefaultsApi.pigeonChannelCodec;
      const readChannel = BasicMessageChannel<Object?>(
        '${prefix}getValue',
        codec,
      );
      const writeChannel = BasicMessageChannel<Object?>('${prefix}set', codec);
      Object? value = 'future-unknown-mode';
      bool fail = false;
      final writes = <Object?>[];
      void checkArgs(List<Object?> a) {
        expect(a.first, SharedPreferencesAppearanceStore.key);
        expect(
          (a.last as ios.SharedPreferencesPigeonOptions).suiteName,
          isNull,
        );
      }

      messenger.setMockDecodedMessageHandler(readChannel, (message) async {
        final a = message! as List<Object?>;
        checkArgs(a);
        return <Object?>[value];
      });
      messenger.setMockDecodedMessageHandler(writeChannel, (message) async {
        final a = message! as List<Object?>;
        checkArgs(a);
        writes.add(a[1]);
        if (fail) return <Object?>['fixture-failure', 'synthetic', null];
        value = a[1];
        return <Object?>[null];
      });
      try {
        final store = SharedPreferencesAppearanceStore();
        expect(await store.read(), AppearanceMode.system);
        await store.write(AppearanceMode.dark);
        expect(
          await SharedPreferencesAppearanceStore().read(),
          AppearanceMode.dark,
        );
        fail = true;
        await expectLater(
          store.write(AppearanceMode.light),
          throwsA(isA<PlatformException>()),
        );
        expect(value, 'dark');
        expect(writes, ['dark', 'light']);
        value = 42;
        final cubit = AppearanceCubit(
          store: SharedPreferencesAppearanceStore(),
        );
        await settle();
        expect(cubit.state, AppearanceMode.system);
        expect(cubit.storageStatus.value, AppearanceStorageStatus.readFailed);
        await cubit.close();
      } finally {
        messenger.setMockDecodedMessageHandler(readChannel, null);
        messenger.setMockDecodedMessageHandler(writeChannel, null);
        SharedPreferencesAsyncPlatform.instance = old;
      }
    },
  );

  testWidgets(
    'blocked production entry never opens injected appearance store',
    (t) async {
      final store = ControlledStore();
      await t.pumpWidget(
        buildFamiliarEntry(
          FamiliarBuildConfig.parse(
            declaredFlavor: 'prod',
            origin: 'https://example.test',
            protocol: FamiliarBuildConfig.expectedProtocol,
          ),
          appearanceStore: store,
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Not connected'), findsOneWidget);
      expect(find.byType(FamiliarApp), findsNothing);
      expect(store.reads, isEmpty);
      expect(store.writes, isEmpty);
    },
  );
}
