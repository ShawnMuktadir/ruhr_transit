import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:ruhr_transit/core/config/app_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Reads docs/version.json from the website, at most once a day. The last
/// answer is kept on the phone, so a required update still shows offline.
class UpdateChecker {
  UpdateChecker(
    this._dio,
    this._preferences, {
    this.url = AppConfig.versionInfoUrl,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const checkedAtKey = 'update_check_checked_at_v1';
  static const answerKey = 'update_check_answer_v1';
  static const dismissedKey = 'update_check_dismissed_v1';
  static const interval = Duration(days: 1);

  final Dio _dio;
  final SharedPreferencesAsync _preferences;
  final String url;
  final DateTime Function() _now;

  /// The website's answer: fresh when the last check is a day old or more,
  /// otherwise (or when offline) the kept one. Null when there is none.
  Future<String?> versionInfo() async {
    final kept = await _preferences.getString(answerKey);
    final checkedAt = await _preferences.getInt(checkedAtKey);
    final now = _now();
    if (kept != null &&
        checkedAt != null &&
        now.difference(DateTime.fromMillisecondsSinceEpoch(checkedAt)) <
            interval) {
      return kept;
    }
    try {
      final response = await _dio.get<String>(url);
      final body = response.data;
      if (body == null) return kept;
      await _preferences.setString(answerKey, body);
      await _preferences.setInt(checkedAtKey, now.millisecondsSinceEpoch);
      return body;
    } on DioException catch (e) {
      debugPrint('Could not check for updates: ${e.type}');
      return kept;
    }
  }

  /// The version whose banner the user closed.
  Future<String?> dismissed() => _preferences.getString(dismissedKey);

  Future<void> dismiss(String version) =>
      _preferences.setString(dismissedKey, version);
}
