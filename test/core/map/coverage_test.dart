import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ruhr_transit/core/map/base_map.dart';

void main() {
  test('the map covers Germany and the towns just across its borders', () {
    const covered = {
      'Bochum': LatLng(51.4787, 7.2236),
      'Selfkant, westernmost Germany': LatLng(51.05, 5.87),
      'Görlitz, easternmost Germany': LatLng(51.15, 14.99),
      'List auf Sylt, northernmost': LatLng(55.02, 8.43),
      'Oberstdorf, southernmost': LatLng(47.40, 10.28),
      'Venlo': LatLng(51.3704, 6.1724),
      'Maastricht': LatLng(50.8500, 5.6889),
      'Enschede': LatLng(52.2220, 6.8930),
      'Strasbourg': LatLng(48.5850, 7.7350),
      'Basel': LatLng(47.5476, 7.5897),
      'Salzburg': LatLng(47.8128, 13.0456),
      'Szczecin': LatLng(53.4285, 14.5528),
    };
    for (final MapEntry(key: name, value: place) in covered.entries) {
      expect(BaseMap.coverage.contains(place), isTrue, reason: name);
    }
  });

  test('further away the map is not loaded', () {
    const outside = {
      'Amsterdam': LatLng(52.3676, 4.9041),
      'Brussels': LatLng(50.8503, 4.3517),
      'Paris': LatLng(48.8566, 2.3522),
      'Copenhagen': LatLng(55.6761, 12.5683),
      'Warsaw': LatLng(52.2297, 21.0122),
      'Vienna': LatLng(48.2082, 16.3738),
      'Milan': LatLng(45.4642, 9.1900),
    };
    for (final MapEntry(key: name, value: place) in outside.entries) {
      expect(BaseMap.coverage.contains(place), isFalse, reason: name);
    }
  });

  test('the credit names both licences', () {
    expect(
      BaseMap.attribution(DateTime(2026, 12, 25)),
      '© GeoBasis-DE / BKG 2026 CC BY 4.0 · © BKG 2026 dl-de/by-2-0',
    );
  });
}
