import 'package:ruhr_transit/core/domain/transport_mode.dart';
import 'package:ruhr_transit/core/network/efa_product.dart';

/// Readers for fields that departure monitor and trip responses share, so
/// both show lines, times and notes the same way.

/// Most lines have `disassembledName` (`RE16`); long-distance trains don't,
/// so `number` (`945`) and then `name` are the fallbacks. Some long-distance
/// trains have none of these (seen live: a DB high-speed train to Stuttgart),
/// and only the product name (`Zug`) is left. `tripCode` is no substitute: it
/// is not the train number.
///
/// Long-distance trains send only their number (`905`); their type
/// (`properties.trainType`, e.g. `ICE`, `FLX`, `EN`) goes in front of it.
String readEfaLine(Map<String, Object?> transportation) {
  if (readNonEmptyString(transportation['disassembledName']) case final line?) {
    return line;
  }
  if (readNonEmptyString(transportation['number']) case final number?) {
    final type = switch (transportation['properties']) {
      {'trainType': final String type} when type.isNotEmpty => type,
      _ => null,
    };
    return type != null && RegExp(r'^\d+$').hasMatch(number)
        ? '$type $number'
        : number;
  }
  if (readNonEmptyString(transportation['name']) case final line?) return line;
  if (transportation['product'] case {
    'name': final String product,
  } when product.isNotEmpty) {
    return product;
  }
  throw const FormatException('Transportation without line name');
}

/// Null when EFA sends a product class the app does not know.
TransportMode? readEfaMode(Map<String, Object?> transportation) =>
    switch (transportation['product']) {
      {'class': final int productClass} => transportModeForProductClass(
        productClass,
      ),
      _ => null,
    };

/// Rail replacement ("Ersatzverkehr", e.g. "SEV RE 42"): a bus where the
/// timetable has a train, in EFA's own product class 17.
bool readEfaReplacement(Map<String, Object?> transportation) =>
    switch (transportation['product']) {
      {'class': 17} => true,
      _ => false,
    };

/// EFA sends UTC timestamps like `2026-10-25T17:13:00Z`.
DateTime? readEfaTime(Object? value) =>
    value is String ? DateTime.parse(value) : null;

String? readNonEmptyString(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// Only realtime incident hints (`RTIncidentCall`). `Timetable` hints are
/// amenities like "WLAN verfügbar" that would bury the important ones.
List<String> readEfaRealtimeNotes(Object? hints) {
  if (hints is! List<Object?>) return const [];
  return {
    for (final hint in hints)
      if (hint case {
        'type': 'RTIncidentCall',
        'content': final String content,
      } when content.isNotEmpty)
        content,
  }.toList();
}

/// Whether EFA marks the run as not the timetable's: an added train, for
/// example in place of a cancelled one (`EXTRA_TRIP`), extra stops
/// (`EXTRA_STOPS`) or another route (`DEVIATION`). VRR often has no
/// platforms for such runs.
bool readEfaChangedRun(Object? realtimeStatus) =>
    realtimeStatus is List<Object?> &&
    realtimeStatus.any(_changedRunStatus.contains);

const _changedRunStatus = {'EXTRA_TRIP', 'EXTRA_STOPS', 'DEVIATION'};

/// A stop name, trimmed and with single spaces: EFA sometimes sends two
/// ("Bochum  Gesundheitscampus"). Null when missing or empty.
String? readEfaStopName(Object? json) => switch (json) {
  final String name when name.trim().isNotEmpty => name.trim().replaceAll(
    RegExp(r'\s+'),
    ' ',
  ),
  _ => null,
};

/// EFA shortens long names in trips and runs with a town code: "GE Buer
/// Rath. Kunstmuseum", "BO-Bochumer Ver./Jahrhunderth.".
final _townCode = RegExp(r'^[A-ZÄÖÜ]{1,3}[ -]');

/// The name of a stop or platform in a trip or run, like [readEfaStopName].
/// A name EFA shortened with a town code is written out from the stop's
/// own name and town, as stop search shows it: "Gelsenkirchen Buer
/// Rathaus/Kunstmuseum".
String? readEfaTripStopName(Map<String, Object?> json) {
  final name = readEfaStopName(json['name']);
  if (name == null || !_townCode.hasMatch(name)) return name;
  final stop = switch (json) {
    {'type': 'stop'} => json,
    {'parent': final Map<String, Object?> parent} => parent,
    _ => null,
  };
  if (stop case {
    'type': 'stop',
    'disassembledName': final String short,
    'parent': {'type': 'locality', 'name': final String town},
  } when short.trim().isNotEmpty) {
    final full = readEfaStopName(short)!;
    return full.startsWith('$town ') ? full : '$town $full';
  }
  return name;
}
