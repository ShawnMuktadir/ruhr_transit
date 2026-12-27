import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:ruhr_transit/features/favourites/data/stop_json.dart';
import 'package:ruhr_transit/features/stop_search/domain/stop.dart';

/// Saved journeys. A journey is identified by its stop IDs (start, the stop
/// on the way or '' without one, destination), so the same trip cannot be
/// saved twice. The stops themselves are stored whole (as
/// JSON, in the same format as favourite stops), so the list shows without
/// a network request.
@DataClassName('FavouriteJourneyRow')
class FavouriteJourneys extends Table {
  TextColumn get fromId => text()();
  TextColumn get toId => text()();

  /// '' without a stop on the way: a key column cannot be null. Added in
  /// schema version 2.
  TextColumn get viaId => text().withDefault(const Constant(''))();
  TextColumn get fromStop => text().map(const StopConverter())();
  TextColumn get toStop => text().map(const StopConverter())();

  /// Added in schema version 2.
  TextColumn get viaStop => text().map(const StopConverter()).nullable()();
  TextColumn get label => text().nullable()();
  DateTimeColumn get savedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {fromId, viaId, toId};
}

class StopConverter extends TypeConverter<Stop, String> {
  const StopConverter();

  @override
  Stop fromSql(String fromDb) => stopFromJson(jsonDecode(fromDb));

  @override
  String toSql(Stop value) => jsonEncode(stopToJson(value));
}
