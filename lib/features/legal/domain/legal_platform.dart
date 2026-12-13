/// The devices the legal texts have parts for.
///
/// A part only for one of them is marked in the Markdown with lines of
/// their own, so the app can show only the parts for the device it runs
/// on:
///
/// ```markdown
/// <!-- android -->
/// On Android, ...
/// <!-- /android -->
/// ```
///
/// The website (`tool/build_legal_site.dart`) shows the full text, with
/// the parts for every device: it is the text the stores link to.
///
/// Plain Dart, so the website tool can use it too.
enum LegalPlatform {
  android('Android'),
  ios('iPhone');

  const LegalPlatform(this.label);

  /// The device's name as people know it, the same in every language.
  final String label;

  String get _start => '<!-- $name -->';
  String get _end => '<!-- /$name -->';
}

/// [markdown] for [platform]: without the parts for the other devices.
/// With no platform, every part stays (the website). The marker lines
/// themselves are always taken out.
String legalTextFor(String markdown, {LegalPlatform? platform}) {
  final kept = <String>[];
  LegalPlatform? inside;
  for (final line in markdown.split('\n')) {
    final marker = line.trim();
    final starts = LegalPlatform.values
        .where((p) => p._start == marker)
        .firstOrNull;
    final ends = LegalPlatform.values
        .where((p) => p._end == marker)
        .firstOrNull;
    if (starts != null) {
      if (inside != null) {
        throw FormatException('$marker inside the part for ${inside.name}');
      }
      inside = starts;
    } else if (ends != null) {
      if (inside != ends) throw FormatException('$marker without its start');
      inside = null;
    } else if (inside == null || platform == null || inside == platform) {
      kept.add(line);
    }
  }
  if (inside != null) {
    throw FormatException('The part for ${inside.name} is not closed');
  }
  return kept.join('\n');
}

/// Whether [markdown] has parts for only some devices.
bool hasPlatformParts(String markdown) => LegalPlatform.values.any(
  (p) => markdown.split('\n').any((line) => line.trim() == p._start),
);
