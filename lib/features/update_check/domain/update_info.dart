import 'dart:convert';

import 'package:ruhr_transit/core/version/app_version.dart';

/// What the website says about the versions of one platform.
class UpdateInfo {
  const UpdateInfo({required this.latest, required this.minimum});

  /// The newest version in the store.
  final AppVersion latest;

  /// Older versions no longer work and must be updated.
  final AppVersion minimum;

  /// Reads docs/version.json for [platform] (`android` or `ios`); null when
  /// the file has no valid entry for it.
  static UpdateInfo? tryParse(String json, String platform) {
    try {
      final entry = (jsonDecode(json) as Map<String, dynamic>)[platform];
      if (entry is! Map<String, dynamic>) return null;
      final latest = AppVersion.tryParse('${entry['latest']}');
      final minimum = AppVersion.tryParse('${entry['minimum']}');
      if (latest == null || minimum == null) return null;
      return UpdateInfo(latest: latest, minimum: minimum);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}

enum UpdateStatus { upToDate, available, required }

/// What the app should show for [current]. A dismissed version keeps the
/// banner away until a newer one comes out; a required update can't be
/// dismissed.
UpdateStatus updateStatus(
  AppVersion current,
  UpdateInfo? info, {
  AppVersion? dismissed,
}) {
  if (info == null) return UpdateStatus.upToDate;
  if (current < info.minimum) return UpdateStatus.required;
  if (current < info.latest && (dismissed == null || dismissed < info.latest)) {
    return UpdateStatus.available;
  }
  return UpdateStatus.upToDate;
}
