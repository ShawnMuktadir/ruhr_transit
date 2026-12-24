import 'package:dio/dio.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/core/network/request_result.dart';
import 'package:ruhr_transit/features/stop_search/data/efa_stop_remote_source.dart';
import 'package:ruhr_transit/features/stop_search/data/stop_mapper.dart';
import 'package:ruhr_transit/features/stop_search/domain/stop.dart';
import 'package:ruhr_transit/features/stop_search/domain/stop_repository.dart';

class StopRepositoryImpl implements StopRepository {
  StopRepositoryImpl(this._remote);

  final EfaStopRemoteSource _remote;

  /// Only the newest query matters; older requests should not use up
  /// bandwidth or the API's goodwill.
  final _latest = LatestRequest();

  @override
  Future<Result<List<Stop>>> searchStops(
    String query, {
    bool includeAddresses = false,
  }) => _latest.run(
    (cancelToken) => requestResult(() async {
      final json = await _remote.findStops(query, cancelToken: cancelToken);
      final found = mapStopFinderResponse(
        json,
        includeAddresses: includeAddresses,
      );
      final town = bestTownOf(json);
      if (town == null) return found;
      final stations = await _stationsIn(town, cancelToken);
      return [
        ...stations,
        for (final stop in found)
          if (!stations.contains(stop)) stop,
      ];
    }),
  );

  /// The stations of [town], best first: what someone typing a town's name
  /// most likely wants, though EFA answers with the town. Asks for
  /// "Venlo Bf" for Venlo and keeps only stops in that town ("Arnhem Bf" finds
  /// Stuttgart Hbf). Empty when that fails: the first answer still counts.
  Future<List<Stop>> _stationsIn(String town, CancelToken cancelToken) async {
    try {
      final json = await _remote.findStops(
        '$town Bf',
        cancelToken: cancelToken,
      );
      return [
        for (final stop in mapStopFinderResponse(json))
          if (stop.locality == town) stop,
      ];
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      return const [];
    } on Object {
      return const [];
    }
  }

  @override
  Future<Result<Stop?>> locationAt({
    required double latitude,
    required double longitude,
  }) => requestResult(() async {
    final json = await _remote.findAt(latitude: latitude, longitude: longitude);
    return mapCoordLookupResponse(json);
  });
}
