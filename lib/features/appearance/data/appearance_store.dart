import 'package:shared_preferences/shared_preferences.dart';

import '../domain/appearance_mode.dart';

/// The only value this adapter may read or write. No authentication, account,
/// diagnostic, or chat data belongs in ordinary platform preferences.
abstract interface class AppearanceStore {
  Future<AppearanceMode> read();
  Future<void> write(AppearanceMode mode);
}

class SharedPreferencesAppearanceStore implements AppearanceStore {
  SharedPreferencesAppearanceStore();

  static const key = 'familiar.appearance.mode.v1';
  SharedPreferencesAsync? _preferences;
  SharedPreferencesAsync get _prefs =>
      _preferences ??= SharedPreferencesAsync();

  @override
  Future<AppearanceMode> read() async {
    return switch (await _prefs.getString(key)) {
      'light' => AppearanceMode.light,
      'dark' => AppearanceMode.dark,
      _ => AppearanceMode.system,
    };
  }

  @override
  Future<void> write(AppearanceMode mode) => _prefs.setString(key, mode.name);
}
