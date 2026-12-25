import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:ruhr_transit/core/connectivity/offline_banner.dart';
import 'package:ruhr_transit/core/domain/geo_point.dart';

/// Two maps by the federal mapping agency (BKG), both free of charge, with
/// no access restrictions and no key:
///
/// * basemap.de, the official map of Germany, on top. CC BY 4.0 (WMTS
///   capabilities, checked 2026-11-03). Germany only; elsewhere its images
///   are transparent. Web Mercator zoom 0–19.
/// * TopPlusOpen underneath, so places just across the border (Venlo,
///   Maastricht, Strasbourg, Basel, Salzburg, Szczecin) are not blank.
///   Datenlizenz Deutschland Namensnennung 2.0; outside Germany it is drawn
///   from OpenStreetMap data (BKG terms and data sources, checked
///   2026-12-25). Only loaded within [coverage]; zoom 0–18.
abstract final class BaseMap {
  static const _tiles =
      'https://sgx.geodatenzentrum.de/wmts_basemapde/tile/1.0.0/'
      'de_basemapde_web_raster_{style}/default/GLOBAL_WEBMERCATOR/'
      '{z}/{y}/{x}.png';

  static const _neighbourTiles =
      'https://sgx.geodatenzentrum.de/wmts_topplus_open/tile/1.0.0/'
      '{style}/default/WEBMERCATOR/{z}/{y}/{x}.png';

  static const maxZoom = 19.0;

  static const _neighbourMaxZoom = 18;

  /// Germany and a strip of at least about 30 km beyond its borders:
  /// Germany's outermost points (47.27 to 55.06 north, 5.87 to 15.04 east)
  /// widened by 0.3 degrees north and south and 0.45 east and west. Past it
  /// the map stays blank. The terms of use describe the same area.
  static final coverage = LatLngBounds(
    const LatLng(46.97, 5.42),
    const LatLng(55.36, 15.49),
  );

  /// The credits the two licences ask for, with the year of the last data
  /// retrieval; tiles are fetched live, so the current year:
  /// "© GeoBasis-DE / BKG (year) CC BY 4.0" for basemap.de and
  /// "© BKG (year) dl-de/by-2-0" for TopPlusOpen. TopPlusOpen's data sources
  /// link is in the terms of use.
  static String attribution(DateTime now) =>
      '© GeoBasis-DE / BKG ${now.year} CC BY 4.0 · '
      '© BKG ${now.year} dl-de/by-2-0';

  /// The most map images kept on disk, so maps open faster and BKG gets
  /// fewer requests. flutter_map's default of 1 GB is far too much here.
  static const maxCacheBytes = 100 * 1000 * 1000;

  /// Makes the provider of the map images; tests replace it, as the disk
  /// cache needs a plugin that does not run there.
  @visibleForTesting
  static TileProvider Function() tileProvider = _cachedTiles;

  static TileProvider _cachedTiles() => NetworkTileProvider(
    cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
      maxCacheSize: maxCacheBytes,
    ),
  );

  /// The colour map, or in dark mode the grey one inverted: basemap.de
  /// has no dark style, and a bright map in a dark app glares.
  static Widget tiles(BuildContext context) => const _Tiles();

  /// The licence credit in the map's corner. Not flutter_map's attribution
  /// widget: that one cannot wrap, so narrow screens and large text cut off
  /// the credit the licence asks for.
  static Widget credit(BuildContext context, DateTime now) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Align(
      alignment: AlignmentDirectional.bottomEnd,
      child: ColoredBox(
        // Readable on the light and the dark map alike.
        color: colors.surface.withValues(alpha: 0.85),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            attribution(now),
            style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurface),
          ),
        ),
      ),
    );
  }
}

/// Holds one provider per map: a new one on every build would reload the
/// images.
class _Tiles extends StatefulWidget {
  const _Tiles();

  @override
  State<_Tiles> createState() => _TilesState();
}

class _TilesState extends State<_Tiles> {
  late final _provider = BaseMap.tileProvider();
  late final _neighbourProvider = BaseMap.tileProvider();

  /// Loads the map again when the phone is back online: images that failed
  /// offline otherwise stay grey until the page is opened again.
  final _reset = StreamController<void>.broadcast();

  @override
  void dispose() {
    unawaited(_reset.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Inverted as a whole: a filter on each tile leaves faint lines between
    // them.
    Widget themed(Widget layer) =>
        dark ? darkModeTilesContainerBuilder(context, layer) : layer;
    final neighbours = TileLayer(
      urlTemplate: BaseMap._neighbourTiles,
      additionalOptions: {'style': dark ? 'web_grau' : 'web'},
      userAgentPackageName: 'de.muktadir.ruhrtransit',
      maxNativeZoom: BaseMap._neighbourMaxZoom,
      tileBounds: BaseMap.coverage,
      tileProvider: _neighbourProvider,
      reset: _reset.stream,
      evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
    );
    final germany = TileLayer(
      urlTemplate: BaseMap._tiles,
      additionalOptions: {'style': dark ? 'grau' : 'farbe'},
      userAgentPackageName: 'de.muktadir.ruhrtransit',
      maxNativeZoom: BaseMap.maxZoom.toInt(),
      tileProvider: _provider,
      reset: _reset.stream,
      // Failed images are tried again once they scroll back into view.
      evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
    );
    return OnReconnect(
      onReconnect: () => _reset.add(null),
      // basemap.de on top: more detailed in Germany, transparent elsewhere,
      // where TopPlusOpen shows through.
      child: Stack(
        fit: StackFit.expand,
        children: [themed(neighbours), themed(germany)],
      ),
    );
  }
}

LatLng toLatLng(GeoPoint point) => LatLng(point.latitude, point.longitude);
