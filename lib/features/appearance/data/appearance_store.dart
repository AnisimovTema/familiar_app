import 'package:flutter/services.dart';

import '../domain/appearance_mode.dart';

/// The only value this adapter may read or write. No authentication, account,
/// diagnostic, or chat data belongs in ordinary platform preferences.
abstract interface class AppearanceStore {
  Future<AppearanceMode> read();
  Future<void> write(AppearanceMode mode);
}

/// App-owned native storage restricted to one nonsecret preference. The Dart
/// wire never carries a key or arbitrary value; the host enforces demo scope.
class PlatformAppearanceStore implements AppearanceStore {
  static const channel = MethodChannel(
    'tech.restoreinternet.familiar/appearance_preference_v1',
  );

  @override
  Future<AppearanceMode> read() async =>
      switch (await channel.invokeMethod<String>('read')) {
        'light' => AppearanceMode.light,
        'dark' => AppearanceMode.dark,
        _ => AppearanceMode.system,
      };

  @override
  Future<void> write(AppearanceMode mode) async {
    final accepted = await channel.invokeMethod<bool>('write', mode.name);
    if (accepted != true) throw PlatformException(code: 'unconfirmed');
  }
}
