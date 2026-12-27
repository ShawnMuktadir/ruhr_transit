import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/features/whats_new/domain/app_version.dart';

/// What changed in one version, in the user's words: a few short lines,
/// each its own text in the ARB files.
class ReleaseNote {
  const ReleaseNote(this.version, this.items);

  final String version;
  final List<String> Function(AppLocalizations l10n) items;

  AppVersion get parsed => AppVersion.tryParse(version)!;
}

/// Shown once after an update, and under "What's new" in Settings. Newest
/// first. For a release: add an entry with its version (as in pubspec.yaml)
/// and its lines as texts in all six ARB files, e.g.
///
/// ```dart
/// ReleaseNote('1.1.0', (l10n) => [l10n.whatsNew110Via, l10n.whatsNew110Map]),
/// ```
///
/// Versions without an entry show nothing.
const releaseNotes = <ReleaseNote>[];

/// The notes of the versions after [seen] up to [current], newest first.
List<ReleaseNote> notesAfter(
  AppVersion seen,
  AppVersion current,
  List<ReleaseNote> notes,
) => [
  for (final note in notes)
    if (note.parsed > seen && note.parsed <= current) note,
]..sort((a, b) => b.parsed.compareTo(a.parsed));

/// The notes up to [current], newest first: for Settings, so a note for a
/// version not released yet stays hidden.
List<ReleaseNote> notesUpTo(AppVersion current, List<ReleaseNote> notes) =>
    notesAfter(const AppVersion(0, 0, 0), current, notes);
