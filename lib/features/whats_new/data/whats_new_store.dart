import 'package:shared_preferences/shared_preferences.dart';

/// The version whose "What's new" the user has seen, on this phone only.
class WhatsNewStore {
  const WhatsNewStore(this._preferences);

  static const storageKey = 'whats_new_seen_version_v1';

  final SharedPreferencesAsync _preferences;

  /// Null on a new install: nothing was recorded yet.
  Future<String?> lastSeen() => _preferences.getString(storageKey);

  Future<void> markSeen(String version) =>
      _preferences.setString(storageKey, version);
}
