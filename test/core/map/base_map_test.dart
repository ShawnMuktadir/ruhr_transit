import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ruhr_transit/core/connectivity/connectivity.dart';
import 'package:ruhr_transit/core/map/base_map.dart';

import '../../helpers/fake_connectivity.dart';

/// Counts the map images asked for. The network itself fails in tests,
/// so each image ends as an error, like offline.
class _CountingTiles extends NetworkTileProvider {
  _CountingTiles() : super(cachingProvider: const DisabledMapCachingProvider());

  int requests = 0;

  @override
  ImageProvider getImageWithCancelLoadingSupport(
    TileCoordinates coordinates,
    TileLayer options,
    Future<void> cancelLoading,
  ) {
    requests++;
    return super.getImageWithCancelLoadingSupport(
      coordinates,
      options,
      cancelLoading,
    );
  }
}

void main() {
  late _CountingTiles provider;
  final original = BaseMap.tileProvider;

  setUp(() {
    provider = _CountingTiles();
    BaseMap.tileProvider = () => provider;
  });

  tearDown(() => BaseMap.tileProvider = original);

  testWidgets('loads the map again when the phone is back online', (
    tester,
  ) async {
    final connectivity = FakeConnectivitySource();
    final cubit = ConnectivityCubit(connectivity);
    addTearDown(() => unawaited(cubit.close()));
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: const MaterialApp(
          home: FlutterMap(
            options: MapOptions(
              initialCenter: LatLng(51.48, 7.22),
              initialZoom: 12,
            ),
            children: [Builder(builder: BaseMap.tiles)],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final first = provider.requests;
    expect(first, greaterThan(0));

    connectivity.set(online: false);
    await tester.pump();
    await tester.pump();
    expect(provider.requests, first);

    connectivity.set(online: true);
    await tester.pump();
    await tester.pump();
    expect(provider.requests, greaterThan(first));
  });
}
