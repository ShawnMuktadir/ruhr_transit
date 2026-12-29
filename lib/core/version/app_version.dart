/// A version like 1.2.3, as in pubspec.yaml without the build number.
/// Compared part by part, so 1.10.0 is newer than 1.9.0.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;

  /// Reads "1.2.3", "1.2" or "1.2.3+4" (the build number is ignored);
  /// null for anything else.
  static AppVersion? tryParse(String text) {
    final parts = text.trim().split('+').first.split('.');
    if (parts.isEmpty || parts.length > 3) return null;
    final numbers = [for (final part in parts) int.tryParse(part)];
    if (numbers.any((n) => n == null || n < 0)) return null;
    return AppVersion(
      numbers[0]!,
      numbers.length > 1 ? numbers[1]! : 0,
      numbers.length > 2 ? numbers[2]! : 0,
    );
  }

  @override
  int compareTo(AppVersion other) =>
      switch ((major.compareTo(other.major), minor.compareTo(other.minor))) {
        (final m, _) when m != 0 => m,
        (_, final n) when n != 0 => n,
        _ => patch.compareTo(other.patch),
      };

  bool operator >(AppVersion other) => compareTo(other) > 0;
  bool operator <(AppVersion other) => compareTo(other) < 0;
  bool operator <=(AppVersion other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}
