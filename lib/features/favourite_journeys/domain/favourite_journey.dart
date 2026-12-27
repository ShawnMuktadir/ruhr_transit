import 'package:ruhr_transit/features/stop_search/domain/stop.dart';

/// A trip the user saved to plan again with one tap: start, an optional stop
/// on the way, destination and an optional label of their own (e.g. "Work,
/// RE1 at 7:40").
class FavouriteJourney {
  const FavouriteJourney({
    required this.from,
    required this.to,
    required this.savedAt,
    this.via,
    this.label,
  });

  final Stop from;
  final Stop to;

  /// A stop every trip passes through, or null.
  final Stop? via;

  /// Orders the list; kept on undo, so a restored journey returns to its
  /// place.
  final DateTime savedAt;

  /// Null or non-empty.
  final String? label;

  /// One journey per direction and stop on the way: Bochum → Dortmund, the
  /// way back, and Bochum → via Herne → Dortmund are three.
  bool connects(Stop from, Stop to, {Stop? via}) =>
      this.from == from && this.to == to && this.via == via;

  FavouriteJourney withLabel(String? label) => FavouriteJourney(
    from: from,
    to: to,
    via: via,
    savedAt: savedAt,
    label: label == null || label.trim().isEmpty ? null : label.trim(),
  );

  @override
  String toString() =>
      'FavouriteJourney(${from.id} → ${via == null ? '' : '${via!.id} → '}'
      '${to.id})';
}
